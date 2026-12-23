import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/open_file.dart';
import '../widgets/open_url.dart';
import '../widgets/save_file.dart';
import 'campaign_providers.dart';
import 'sheet_editor.dart';
import '../app/app_host.dart';

typedef PickSheet = Future<Upload?> Function();

const _sheetTypes = file_selector.XTypeGroup(
  label: 'PDFs and pictures',
  extensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'gif'],
  uniformTypeIdentifiers: [
    'com.adobe.pdf',
    'public.png',
    'public.jpeg',
    'org.webmproject.webp',
    'com.compuserve.gif',
  ],
);

/// Asks for a sheet file: a PDF or a picture. Null when cancelled.
Future<Upload?> pickSheet() async {
  final file = await file_selector.openFile(acceptedTypeGroups: const [_sheetTypes]);
  if (file == null) return null;
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    contentType: sheetContentType(file.name) ?? 'application/octet-stream',
  );
}

/// How screens ask for a sheet file. Tests swap in one of their own.
final sheetPickerProvider = Provider<PickSheet>((ref) => pickSheet);

/// The blank sheets a campaign's members can start from.
final sheetSourcesProvider = FutureProvider.autoDispose.family<SheetSourcesOut, String>(
  (ref, id) => campaignClient(ref).sheetSources(id),
);

/// A member's character sheet on their roster row: an uploaded PDF or
/// picture, or a link to one elsewhere. Whoever sees the campaign can open it;
/// the member and the GM ([canEdit]) can add, fill in, replace and remove it.
/// Mirrors the sheet part of the web's `MemberRow.tsx`.
class MemberSheet extends ConsumerStatefulWidget {
  const MemberSheet({
    super.key,
    required this.campaignId,
    required this.member,
    required this.name,
    required this.canEdit,
  });

  final String campaignId;
  final CampaignMemberOut member;

  /// Whose sheet: the character's name, or the player's.
  final String name;
  final bool canEdit;

  @override
  ConsumerState<MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends ConsumerState<MemberSheet> {
  bool _busy = false;

  CampaignMemberOut get _m => widget.member;
  String get _key => _m.userId;

  void _tell(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<T?> _run<T>(Future<T> Function(GrimoireClient client) action) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return null;
    setState(() => _busy = true);
    try {
      final result = await action(client);
      campaignChanged(ref, widget.campaignId);
      return result;
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Download?> _download() async {
    final client = ref.read(activeClientProvider);
    if (client == null) return null;
    try {
      return await client.campaignMemberSheet(widget.campaignId, _m.id!);
    } on GrimoireException catch (e) {
      if (mounted) _tell(describeError(e));
      return null;
    }
  }

  String _fileName(Download file) =>
      file.filename ?? _m.characterSheetFilename ?? 'character-sheet.pdf';

  Future<void> _open() async {
    if (sheetKindOf(_m) == SheetKind.link) {
      final opened = await ref.read(openUrlProvider)(Uri.parse(_m.characterSheetUrl!.trim()));
      if (!opened && mounted) _tell("Couldn't open the link.");
      return;
    }
    final file = await _download();
    if (file == null || !mounted) return;
    final name = _fileName(file);
    if (!canOpenFile(name)) return _saveFile(file);
    final opened = await ref.read(openFileProvider)(name, file.bytes);
    if (!opened && mounted) {
      _tell('No app on this ${ref.read(appHostProvider).device} opens $name.');
    }
  }

  Future<void> _saveCopy() async {
    final file = await _download();
    if (file != null && mounted) await _saveFile(file);
  }

  Future<void> _saveFile(Download file) async {
    final path = await ref.read(saveBytesProvider)(safeFileName(_fileName(file)), file.bytes);
    if (path != null && mounted) _tell('Saved to $path');
  }

  /// Whether to go on replacing the sheet there; offers to save it first.
  Future<bool> _replaceOk() async {
    final kind = sheetKindOf(_m);
    if (kind == SheetKind.none) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace the sheet?'),
            content: SizedBox(
              width: 400,
              child: Text(
                kind == SheetKind.link
                    ? 'This takes the place of the link to ${widget.name}’s sheet.'
                    : 'This takes the place of ${widget.name}’s sheet, and the one there now '
                          "can't be got back. Save a copy first if you may want it.",
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              if (kind == SheetKind.file)
                OutlinedButton.icon(
                  key: const Key('replace-save-first'),
                  onPressed: _saveCopy,
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Save a copy…'),
                ),
              FilledButton(
                key: const Key('confirm'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _upload() async {
    if (!await _replaceOk()) return;
    final picked = await ref.read(sheetPickerProvider)();
    if (picked == null) return;
    final type = sheetContentType(picked.filename);
    if (type == null) {
      _tell('${picked.filename} is not a PDF or a picture.');
      return;
    }
    if (picked.bytes.length > maxSheetBytes) {
      _tell('${picked.filename} is too big for a sheet: the limit is 15 MB.');
      return;
    }
    final made = await _run(
      (client) => client.uploadCampaignMemberSheet(
        widget.campaignId,
        _m.id!,
        Upload(picked.bytes, filename: picked.filename, contentType: type),
      ),
    );
    if (made != null && mounted) _tell('Uploaded ${picked.filename}.');
  }

  Future<void> _fromBlank() async {
    if (!await _replaceOk() || !mounted) return;
    final copied = await showDialog<bool>(
      context: context,
      builder: (_) => _BlankSheetDialog(campaignId: widget.campaignId, memberId: _m.id!),
    );
    if (copied != true || !mounted) return;
    campaignChanged(ref, widget.campaignId);
    await _fill();
  }

  Future<void> _link() async {
    if (sheetKindOf(_m) == SheetKind.file && !await _replaceOk()) return;
    if (!mounted) return;
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _SheetLinkDialog(initial: _m.characterSheetUrl ?? ''),
    );
    if (url == null) return;
    await _run(
      (client) => client.updateCampaignMember(widget.campaignId, _m.userId, characterSheetUrl: url),
    );
  }

  Future<void> _remove() async {
    final link = sheetKindOf(_m) == SheetKind.link;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          link ? 'Remove the link to ${widget.name}’s sheet?' : 'Remove ${widget.name}’s sheet?',
        ),
        content: SizedBox(
          width: 380,
          child: Text(
            link
                ? 'The sheet itself stays where it is.'
                : "It can't be got back. Save a copy first if you may want it.",
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm'),
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await _run(
      (client) => link
          ? client.updateCampaignMember(widget.campaignId, _m.userId, characterSheetUrl: '')
          : client.deleteCampaignMemberSheet(widget.campaignId, _m.id!),
    );
  }

  Future<void> _fill() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          SheetEditor(campaignId: widget.campaignId, memberId: _m.id!, name: widget.name),
    );
    if (saved == true && mounted) {
      campaignChanged(ref, widget.campaignId);
      _tell('Saved ${widget.name}’s sheet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = sheetKindOf(_m);
    if (_m.id == null || (kind == SheetKind.none && !widget.canEdit)) {
      return const SizedBox.shrink();
    }
    final text = Theme.of(context).textTheme;
    final small = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      textStyle: text.bodySmall,
    );
    if (kind == SheetKind.none) {
      return Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<String>(
          key: Key('sheet-add-$_key'),
          enabled: !_busy,
          tooltip: 'Add a character sheet',
          onSelected: _choose,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'upload', child: Text('Upload a sheet…')),
            PopupMenuItem(value: 'blank', child: Text('Start from a blank sheet…')),
            PopupMenuItem(value: 'link', child: Text('Link to a sheet…')),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.note_add_outlined, size: 14, color: GrimoireColors.accent),
                const SizedBox(width: 4),
                Text('Add a sheet', style: text.bodySmall?.copyWith(color: GrimoireColors.accent)),
              ],
            ),
          ),
        ),
      );
    }
    final pdf = isPdfSheet(_m);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      children: [
        TextButton.icon(
          key: Key('sheet-open-$_key'),
          style: small,
          onPressed: _busy ? null : _open,
          icon: Icon(kind == SheetKind.link ? Icons.link : Icons.description_outlined, size: 14),
          label: Text(
            kind == SheetKind.link
                ? 'Character sheet (link)'
                : (_m.characterSheetFilename ?? '').isEmpty
                ? 'Character sheet'
                : _m.characterSheetFilename!,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (widget.canEdit && pdf)
          TextButton.icon(
            key: Key('sheet-fill-$_key'),
            style: small,
            onPressed: _busy ? null : () => _fill(),
            icon: const Icon(Icons.edit_note, size: 16),
            label: const Text('Fill in'),
          ),
        if (kind == SheetKind.file || widget.canEdit)
          PopupMenuButton<String>(
            key: Key('sheet-menu-$_key'),
            enabled: !_busy,
            tooltip: 'Sheet',
            icon: const Icon(Icons.more_horiz, size: 16),
            onSelected: _choose,
            itemBuilder: (_) => [
              if (kind == SheetKind.file)
                const PopupMenuItem(value: 'save', child: Text('Save a copy…')),
              if (widget.canEdit) ...[
                const PopupMenuItem(value: 'upload', child: Text('Replace with a file…')),
                const PopupMenuItem(value: 'blank', child: Text('Replace with a blank sheet…')),
                PopupMenuItem(
                  value: 'link',
                  child: Text(
                    kind == SheetKind.link ? 'Change the link…' : 'Link to a sheet instead…',
                  ),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Text(kind == SheetKind.link ? 'Remove the link' : 'Remove sheet'),
                ),
              ],
            ],
          ),
      ],
    );
  }

  void _choose(String choice) {
    switch (choice) {
      case 'save':
        _saveCopy();
      case 'upload':
        _upload();
      case 'blank':
        _fromBlank();
      case 'link':
        _link();
      case 'remove':
        _remove();
    }
  }
}

/// Picks a blank sheet to copy into a member's slot; pops true once copied.
class _BlankSheetDialog extends ConsumerStatefulWidget {
  const _BlankSheetDialog({required this.campaignId, required this.memberId});

  final String campaignId;
  final String memberId;

  @override
  ConsumerState<_BlankSheetDialog> createState() => _BlankSheetDialogState();
}

class _BlankSheetDialogState extends ConsumerState<_BlankSheetDialog> {
  String? _copying;
  String? _error;

  Future<void> _copy(String type, SheetSourceOut source) async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    setState(() {
      _copying = source.id;
      _error = null;
    });
    try {
      await client.copyBlankSheet(
        widget.campaignId,
        widget.memberId,
        sourceType: type,
        sourceId: source.id,
      );
      if (mounted) Navigator.pop(context, true);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _copying = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sources = ref.watch(sheetSourcesProvider(widget.campaignId));
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 2),
      child: Text(
        label,
        style: text.labelSmall?.copyWith(color: GrimoireColors.textMuted, letterSpacing: 0.6),
      ),
    );
    Widget row(String type, SheetSourceOut s) => ListTile(
      key: Key('blank-$type-${s.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.picture_as_pdf_outlined, size: 18),
      title: Text(s.name),
      enabled: _copying == null,
      trailing: _copying == s.id
          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : null,
      onTap: () => _copy(type, s),
    );
    return AlertDialog(
      title: const Text('Start from a blank sheet'),
      content: SizedBox(
        width: 440,
        height: 360,
        child: AsyncBody(
          value: sources,
          onRetry: () => ref.invalidate(sheetSourcesProvider(widget.campaignId)),
          data: (s) {
            if (s.books.isEmpty && s.files.isEmpty) {
              return Text(
                'No blank sheets to start from. Form-fillable PDFs filed as character sheets for '
                "this campaign's system show here, and so do the campaign's own PDFs.",
                style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
              );
            }
            return ListView(
              children: [
                Text(
                  'A copy goes in the sheet slot, ready to fill in.',
                  style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
                    ),
                  ),
                if (s.books.isNotEmpty) ...[
                  heading('FROM THE LIBRARY'),
                  for (final b in s.books) row('book', b),
                ],
                if (s.files.isNotEmpty) ...[
                  heading("FROM THE CAMPAIGN'S FILES"),
                  for (final f in s.files) row('file', f),
                ],
              ],
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}

/// Asks for a link to a sheet kept elsewhere; pops with it.
class _SheetLinkDialog extends StatefulWidget {
  const _SheetLinkDialog({required this.initial});

  final String initial;

  @override
  State<_SheetLinkDialog> createState() => _SheetLinkDialogState();
}

class _SheetLinkDialogState extends State<_SheetLinkDialog> {
  late final _url = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _save() {
    final url = _url.text.trim();
    if (!isSheetLink(url)) {
      setState(() => _error = 'Enter a web address starting with https://');
      return;
    }
    Navigator.pop(context, url);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Link to a sheet'),
    content: SizedBox(
      width: 420,
      child: TextField(
        key: const Key('sheet-link'),
        controller: _url,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(
          labelText: 'Web address',
          hintText: 'https://www.dndbeyond.com/characters/…',
          errorText: _error,
        ),
        onSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(key: const Key('sheet-link-save'), onPressed: _save, child: const Text('Save')),
    ],
  );
}

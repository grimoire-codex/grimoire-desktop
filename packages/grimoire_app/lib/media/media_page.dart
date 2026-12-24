import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/current_user.dart';
import '../share/share_links.dart';
import '../widgets/async_body.dart';
import '../widgets/open_file.dart';
import '../widgets/save_file.dart';
import 'add_to_campaign.dart';
import 'gallery_kind.dart';
import 'tag_editor.dart';
import '../widgets/compact.dart';
import '../app/app_host.dart';
import '../offline/offline_button.dart';

// The page an item of a gallery opens on: a toolbar (back, previous and
// next, versions, downloads, a share link, adding it to a campaign), the item itself, and
// its details beside it. Maps and tokens each fill in their own parts.

/// Shows [message], dropping any still waiting, so the newest is seen.
void mediaTell(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Asks where to save [name], then fetches it with [open] and writes it there,
/// saying how it went.
Future<void> saveMediaDownload(
  BuildContext context,
  WidgetRef ref,
  String name,
  Future<StreamedDownload> Function() open,
) async {
  try {
    final path = await ref.read(saveStreamProvider)(name, () {
      if (context.mounted) mediaTell(context, 'Downloading $name…');
      return open();
    });
    if (path != null && context.mounted) mediaTell(context, 'Saved to $path');
  } on GrimoireException catch (e) {
    if (context.mounted) mediaTell(context, describeError(e));
  } on FileSystemException catch (e) {
    if (context.mounted) mediaTell(context, "Couldn't save the file: ${e.message}");
  }
}

/// Opens item [id] of [type] in the app the computer uses for its kind: an
/// animated map or token in the video player.
Future<void> openMediaInApp(
  BuildContext context,
  WidgetRef ref, {
  required String type,
  required String id,
  required String name,
}) async {
  try {
    mediaTell(context, 'Opening $name…');
    final file = await ref.read(activeClientProvider)!.mediaFile(type, id);
    final opened = await ref.read(openFileProvider)(file.filename ?? name, file.bytes);
    if (!opened && context.mounted) {
      mediaTell(context, 'No app on this ${ref.read(appHostProvider).device} plays $name.');
    }
  } on GrimoireException catch (e) {
    if (context.mounted) mediaTell(context, describeError(e));
  }
}

/// The name without its extension: `keep` of `keep.png`.
String fileStem(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

typedef SiblingsQuery = ({GalleryKind kind, String folder});

/// The items in a folder, by name: the order Previous and Next walk. Empty for
/// a guest, who can't list the library.
final gallerySiblingsProvider = FutureProvider.autoDispose.family<List<GalleryItem>, SiblingsQuery>(
  (ref, q) async {
    try {
      final page = await q.kind.page(
        ref.watch(activeClientProvider)!,
        const MediaFilter(),
        q.folder,
        100000,
        0,
      );
      return page.items;
    } on GrimoireException catch (e) {
      if (e.statusCode == 403) return const [];
      rethrow;
    }
  },
);

/// One more thing the Download menu offers, beside the file and its versions.
typedef ExtraDownload = ({
  String key,
  String label,
  String hint,
  String name,
  Future<StreamedDownload> Function() open,
});

/// An item's page. Its keys are named by the kind's type: `map-back`,
/// `token-next`.
class MediaPage extends ConsumerWidget {
  const MediaPage({
    super.key,
    required this.kind,
    required this.id,
    required this.title,
    required this.filename,
    required this.folder,
    this.mainId,
    this.versions = const [],
    this.extraDownloads = const [],
    required this.pane,
    required this.details,
    this.arrowsBrowse = true,
    this.shortcuts = const {},
  });

  final GalleryKind kind;
  final String id;
  final String title;
  final String filename;

  /// The gallery folder it sits in, for Previous and Next.
  final String folder;

  /// The main version, when this item is another version of it.
  final String? mainId;
  final List<VersionOption> versions;
  final List<ExtraDownload> extraDownloads;
  final Widget pane;
  final List<Widget> details;

  /// Whether the left and right arrows go to the previous and next item; a
  /// PDF map turns its pages with them instead, through [shortcuts].
  final bool arrowsBrowse;
  final Map<ShortcutActivator, VoidCallback> shortcuts;

  String get _type => kind.type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = isCompact(context);
    final about = ListView(
      key: Key('$_type-details'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: details,
    );
    void go(String to) => context.replace('${kind.route}/${Uri.encodeComponent(to)}');
    final siblings =
        ref.watch(gallerySiblingsProvider((kind: kind, folder: folder))).value ??
        const <GalleryItem>[];
    final at = siblings.indexWhere((s) => s.id == (mainId ?? id));
    final prev = at > 0 ? siblings[at - 1] : null;
    final next = at >= 0 && at < siblings.length - 1 ? siblings[at + 1] : null;
    return CallbackShortcuts(
      bindings: {
        if (arrowsBrowse && prev != null)
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(prev.id),
        if (arrowsBrowse && next != null)
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(next.id),
        ...shortcuts,
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context, ref, siblings.length, at, prev, next, go),
            const Divider(height: 1),
            Expanded(
              child: Flex(
                // The details sit beside the picture, or under it on a phone.
                direction: compact ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 5, child: pane),
                  if (compact) const Divider(height: 1) else const VerticalDivider(width: 1),
                  if (compact)
                    Expanded(flex: 4, child: about)
                  else
                    SizedBox(width: 320, child: about),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    WidgetRef ref,
    int count,
    int at,
    GalleryItem? prev,
    GalleryItem? next,
    void Function(String) go,
  ) {
    final client = ref.read(activeClientProvider)!;
    final settings = ref.watch(uiSettingsProvider).value;
    final guest = ref.watch(isGuestProvider);
    final me = ref.watch(currentUserProvider).value;
    final noun = kind.one;
    final heading = [
      IconButton(
        key: Key('$_type-back'),
        tooltip: 'Back',
        onPressed: () => context.canPop() ? context.pop() : context.go(kind.route),
        icon: const Icon(Icons.arrow_back),
      ),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          title,
          key: Key('$_type-title'),
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      if (at >= 0 && count > 1) ...[
        const SizedBox(width: 12),
        Text(
          '${at + 1} of $count',
          key: Key('$_type-position'),
          style: const TextStyle(color: GrimoireColors.textMuted),
        ),
      ],
    ];
    final steps = [
      IconButton(
        key: Key('$_type-prev'),
        tooltip: prev == null ? 'Previous $noun' : 'Previous $noun: ${prev.name}',
        onPressed: prev == null ? null : () => go(prev.id),
        icon: const Icon(Icons.chevron_left),
      ),
      IconButton(
        key: Key('$_type-next'),
        tooltip: next == null ? 'Next $noun' : 'Next $noun: ${next.name}',
        onPressed: next == null ? null : () => go(next.id),
        icon: const Icon(Icons.chevron_right),
      ),
    ];
    final actions = [
      if (versions.isNotEmpty) ...[
        PopupMenuButton<String>(
          key: Key('$_type-versions'),
          tooltip: 'Switch version',
          onSelected: go,
          itemBuilder: (_) => [
            for (final v in versions)
              CheckedPopupMenuItem(
                key: Key('version-${v.id}'),
                value: v.id,
                checked: v.id == id,
                child: _VersionLabel(v),
              ),
          ],
          child: _MenuLabel(Icons.layers_outlined, '${versions.length} versions'),
        ),
      ],
      PopupMenuButton<String>(
        key: Key('$_type-download'),
        tooltip: 'Download',
        onSelected: (choice) {
          final extra = extraDownloads.where((e) => e.key == choice).firstOrNull;
          if (extra != null) {
            saveMediaDownload(context, ref, extra.name, extra.open);
            return;
          }
          final v = versions.where((v) => v.id == choice).firstOrNull;
          saveMediaDownload(
            context,
            ref,
            v?.filename ?? filename,
            () => client.streamMediaFile(_type, choice),
          );
        },
        itemBuilder: (_) => [
          if (versions.isEmpty)
            PopupMenuItem(
              key: const Key('download-file'),
              value: id,
              child: Text('Download $filename'),
            )
          else
            for (final v in versions)
              PopupMenuItem(key: Key('download-${v.id}'), value: v.id, child: _VersionLabel(v)),
          if (extraDownloads.isNotEmpty) const PopupMenuDivider(),
          for (final e in extraDownloads)
            PopupMenuItem(
              key: Key('download-${e.key}'),
              value: e.key,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.label),
                subtitle: Text(e.hint),
              ),
            ),
        ],
        child: const _MenuLabel(Icons.download_outlined, 'Download'),
      ),
      OfflineButton(type: _type, id: id, title: title),
      ShareButton(type: _type, id: id, title: title),
      if (!guest && settings?.hideCampaigns != true) ...[
        OutlinedButton.icon(
          key: Key('$_type-add-campaign'),
          onPressed: () => addToCampaign(context, type: _type, id: id, name: title, userId: me?.id),
          icon: const Icon(Icons.playlist_add, size: 18),
          label: const Text('Add to campaign'),
        ),
      ],
    ];
    if (isCompact(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Row(children: heading)),
                ...steps,
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          ...heading,
          const Spacer(),
          ...steps,
          for (final a in actions) ...[const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: GrimoireColors.accent),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: GrimoireColors.accent)),
        const Icon(Icons.arrow_drop_down, color: GrimoireColors.accent),
      ],
    ),
  );
}

class _VersionLabel extends StatelessWidget {
  const _VersionLabel(this.v);

  final VersionOption v;

  @override
  Widget build(BuildContext context) {
    final file = versionFilename(v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(versionName(v)),
        if (file.isNotEmpty)
          Text(file, style: const TextStyle(fontSize: 11, color: GrimoireColors.textMuted)),
      ],
    );
  }
}

/// A heading in an item's details, with an action (Edit) at its end.
class DetailHeading extends StatelessWidget {
  const DetailHeading(this.text, {super.key, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Semantics(
          header: true,
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w600, color: GrimoireColors.textDim),
          ),
        ),
        const Spacer(),
        ?action,
      ],
    ),
  );
}

/// A labelled fact in an item's details; [trailing] stands in for the value.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: const TextStyle(fontSize: 13, color: GrimoireColors.textMuted)),
        ),
        if (trailing != null)
          Flexible(
            child: Align(alignment: Alignment.centerLeft, child: trailing),
          )
        else
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}

/// The facts every item's details open with: where it is, its book shelf,
/// its size and resolution.
List<Widget> locationDetails(
  BuildContext context, {
  required String folder,
  String? sourceSystemId,
  int? fileSize,
  int? width,
  int? height,
}) => [
  if (folder.isNotEmpty) DetailRow('Location', folder.split('/').join(' / ')),
  if (sourceSystemId != null)
    DetailRow(
      'Book shelf',
      '',
      trailing: TextButton(
        key: const Key('item-shelf'),
        onPressed: () => context.go('/system/${Uri.encodeComponent(sourceSystemId)}'),
        child: const Text('Open the shelf'),
      ),
    ),
  if (fileSize != null) DetailRow('File size', formatFileSize(fileSize)),
  if (width != null && height != null) DetailRow('Resolution', '$width × $height px'),
];

/// A titled list of tags with an Edit for whoever may change them. [name]
/// names its keys: `<name>-tags`, `<name>-tags-edit`, `<name>-tags-input`.
class TagSection extends StatefulWidget {
  const TagSection({
    super.key,
    required this.title,
    required this.name,
    required this.tags,
    required this.canEdit,
    required this.onSave,
  });

  final String title;
  final String name;
  final List<String> tags;
  final bool canEdit;

  /// Saves the tags; throws to refuse, which keeps the editor open.
  final Future<void> Function(List<String> tags) onSave;

  @override
  State<TagSection> createState() => _TagSectionState();
}

class _TagSectionState extends State<TagSection> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      DetailHeading(
        widget.title,
        action: widget.canEdit && !_editing
            ? TextButton(
                key: Key('${widget.name}-tags-edit'),
                onPressed: () => setState(() => _editing = true),
                child: const Text('Edit'),
              )
            : null,
      ),
      if (_editing)
        TagEditor(
          name: '${widget.name}-tags',
          tags: widget.tags,
          onSave: (t) async {
            await widget.onSave(t);
            if (mounted) setState(() => _editing = false);
          },
          onCancel: () => setState(() => _editing = false),
        )
      else
        TagChips(widget.tags, key: Key('${widget.name}-tags')),
    ],
  );
}

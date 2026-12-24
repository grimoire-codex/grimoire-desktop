import 'package:material_ui/material_ui.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import 'campaign_icons.dart';
import 'wiki_map.dart';
import 'wiki_markdown.dart';
import 'wiki_visibility.dart';
import '../../widgets/compact.dart';

/// What a note's page asks of the notes screen.
abstract interface class NotePageActions {
  void editNote();
  void showHistory();
  void deleteNote();
  void toggleHiddenNote();
  void changeNoteIcon();
  void changeNoteVisibility(String level);
  void changeNoteShares();
  void openLink(WikiPageListItem? page, String? heading);
  void openNote(String id);
}

/// One note as it reads: its title and who wrote it, what may be done with
/// it, its text, and the notes that link to it.
class NotePage extends StatelessWidget {
  const NotePage({
    super.key,
    required this.rights,
    required this.page,
    required this.pages,
    required this.actions,
    required this.markdownKey,
    this.hasDraft = false,
  });

  final CampaignRights rights;
  final WikiPageDetailOut page;
  final List<WikiPageListItem> pages;
  final NotePageActions actions;
  final GlobalKey<WikiMarkdownState> markdownKey;

  /// An unsaved edit to this note is kept on this computer.
  final bool hasDraft;

  @override
  Widget build(BuildContext context) {
    final canEdit = page.canEdit && rights.canWriteNotes;
    final group = rights.isGroup;
    final body = page.body ?? '';
    final isMap = page.pageType == 'map';
    return ListView(
      key: const Key('note-page'),
      padding: EdgeInsets.fromLTRB(pageInset(context), 20, pageInset(context), 40),
      children: [
        HeadingRow(
          align: CrossAxisAlignment.start,
          heading: _title(context, canEdit, group),
          controls: [if (!isCompact(context)) const SizedBox(width: 12), _tools(group)],
        ),
        const SizedBox(height: 16),
        if (hasDraft && canEdit) ...[
          Container(
            key: const Key('draft-notice'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: GrimoireColors.panel,
              border: Border.all(color: GrimoireColors.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.edit_note, size: 18, color: GrimoireColors.accent),
                const SizedBox(width: 8),
                const Expanded(child: Text('You have unsaved changes to this page.')),
                TextButton(onPressed: actions.editNote, child: const Text('Review')),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (isMap) ...[
          WikiMapView(rights: rights, page: page, pages: pages, onOpen: actions.openNote),
          const SizedBox(height: 16),
        ],
        // A map page's text is its description, and may well be empty.
        if (body.trim().isEmpty && !isMap)
          const Text('This page is empty.', style: TextStyle(color: GrimoireColors.textMuted))
        else if (body.trim().isNotEmpty)
          SelectionArea(
            child: WikiMarkdown(
              key: markdownKey,
              body: body,
              campaignId: rights.campaign.id,
              pages: pages,
              currentPageId: page.id,
              onOpen: actions.openLink,
            ),
          ),
        if (page.backlinks.isNotEmpty) ...[
          const SizedBox(height: 24),
          const Row(
            children: [
              Icon(Icons.arrow_back, size: 13, color: GrimoireColors.textMuted),
              SizedBox(width: 6),
              Text(
                'LINKED FROM',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w600,
                  color: GrimoireColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final b in page.backlinks)
                ActionChip(
                  key: Key('backlink-${b.id}'),
                  avatar: b.viaPin
                      ? const Icon(Icons.place_outlined, size: 14)
                      : CampaignIcon(
                          b.icon,
                          color: b.iconColor,
                          fallback: b.pageType == 'map'
                              ? Icons.map_outlined
                              : Icons.description_outlined,
                          size: 14,
                        ),
                  label: Text(b.viaPin ? 'Pinned on ${b.title}' : b.title),
                  onPressed: () =>
                      actions.openLink(pages.where((p) => p.id == b.id).firstOrNull, null),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _title(BuildContext context, bool canEdit, bool group) {
    final icon = CampaignIcon(
      page.icon,
      color: page.iconColor,
      fallback: page.pageType == 'map' ? Icons.map_outlined : Icons.description_outlined,
      size: 22,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (canEdit)
              IconButton(
                key: const Key('page-icon'),
                tooltip: 'Icon',
                onPressed: actions.changeNoteIcon,
                icon: icon,
              )
            else
              Padding(padding: const EdgeInsets.all(8), child: icon),
            const SizedBox(width: 4),
            Expanded(
              child: SelectableText(
                page.title,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (canEdit)
              OutlinedButton.icon(
                key: const Key('page-edit'),
                onPressed: actions.editNote,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
              ),
            if (group)
              VisibilityBadge(
                level: page.visibility,
                authorIsGm: page.createdById == rights.campaign.ownerId,
                onChange: page.canClassify && rights.canWriteNotes
                    ? actions.changeNoteVisibility
                    : null,
                onShares: actions.changeNoteShares,
              ),
            if (page.createdByName != null)
              Text(
                'by ${page.createdByName}',
                style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tools(bool group) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: const Key('page-history'),
        tooltip: 'History',
        onPressed: actions.showHistory,
        icon: const Icon(Icons.history, size: 20),
      ),
      if (group)
        TextButton.icon(
          key: const Key('page-hide'),
          onPressed: actions.toggleHiddenNote,
          icon: Icon(
            page.isHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            size: 16,
          ),
          label: Text(page.isHidden ? 'Unhide' : 'Hide'),
        ),
      if (page.canDelete && rights.canWriteNotes)
        IconButton(
          key: const Key('page-delete'),
          tooltip: 'Delete',
          onPressed: actions.deleteNote,
          icon: const Icon(Icons.delete_outline, size: 20, color: GrimoireColors.danger),
        ),
    ],
  );
}

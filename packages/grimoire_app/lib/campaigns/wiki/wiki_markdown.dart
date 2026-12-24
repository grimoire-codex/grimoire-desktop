import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../../app/theme.dart';
import '../../sources/client_providers.dart';
import '../../widgets/grimoire_image.dart';
import '../../widgets/markdown_view.dart';
import '../campaign_providers.dart';
import '../resource_actions.dart';
import 'wiki_providers.dart';

/// Opens the note a link names, at [heading] if it gave one. [page] is null
/// for a link to a note that doesn't exist (yet).
typedef OpenNote = void Function(WikiPageListItem? page, String? heading);

/// A note's text as the web draws it: `[[links]]` to other notes, embedded
/// Grimoire content, and the GM's `||secrets||` tinted (only the GM ever
/// receives them).
class WikiMarkdown extends ConsumerStatefulWidget {
  const WikiMarkdown({
    super.key,
    required this.body,
    required this.campaignId,
    required this.pages,
    this.currentPageId,
    this.onOpen,
    this.style,
  });

  final String body;
  final String campaignId;
  final List<WikiPageListItem> pages;
  final String? currentPageId;
  final OpenNote? onOpen;
  final TextStyle? style;

  @override
  ConsumerState<WikiMarkdown> createState() => WikiMarkdownState();
}

class WikiMarkdownState extends ConsumerState<WikiMarkdown> {
  final _headings = <String, GlobalKey>{};

  Key _headingKey(String text) =>
      _headings.putIfAbsent(normalizeHeading(text), () => GlobalKey(debugLabel: 'heading $text'));

  /// Scrolls the heading [text] names into view. False when there is none.
  bool scrollToHeading(String text) {
    final context = _headings[normalizeHeading(text)]?.currentContext;
    if (context == null) return false;
    Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 250), alignment: 0.05);
    return true;
  }

  InlineSpan? _link(MarkdownLink link) {
    if (link.href.startsWith(wikiLinkScheme)) return _noteLink(link);
    if (link.href.startsWith(wikiEmbedScheme)) {
      final spec = Uri.decodeComponent(link.href.substring(wikiEmbedScheme.length));
      final embed = parseEmbed(spec);
      if (embed == null) return const TextSpan(text: '');
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: WikiEmbedCard(campaignId: widget.campaignId, embed: embed),
      );
    }
    return null;
  }

  InlineSpan _noteLink(MarkdownLink link) {
    String raw;
    try {
      raw = Uri.decodeComponent(link.href.substring(wikiLinkScheme.length));
    } on ArgumentError {
      raw = link.href.substring(wikiLinkScheme.length);
    }
    final target = parseTarget(raw);
    final page = resolveLink(target, widget.pages);
    void open() {
      final heading = target.heading;
      if (page != null && page.id == widget.currentPageId && heading != null) {
        scrollToHeading(heading);
        return;
      }
      widget.onOpen?.call(page, heading);
    }

    final hint = page == null
        ? (target.pageId != null
              ? 'This link points to a page that no longer exists.'
              : "This page doesn't exist yet - it will be created.")
        : (target.heading != null ? 'Jumps to “${target.heading}”' : null);
    TextStyle styled(TextStyle? s) => page == null
        ? (s ?? link.style).copyWith(
            color: GrimoireColors.danger,
            decorationStyle: TextDecorationStyle.dashed,
            decorationColor: GrimoireColors.danger,
          )
        : (s ?? link.style);
    final style = styled(null);
    final recognizer = widget.onOpen == null ? null : link.tap(open);
    final cursor = widget.onOpen == null ? MouseCursor.defer : SystemMouseCursors.click;
    return TextSpan(
      children: [
        for (final c in link.children)
          if (c is TextSpan)
            TextSpan(
              text: c.text,
              children: c.children,
              style: styled(c.style),
              semanticsLabel: c.semanticsLabel,
              recognizer: recognizer,
              mouseCursor: cursor,
            )
          else
            c,
        // Red and dashed says "missing" only to the eye.
        if (page == null) TextSpan(text: '', semanticsLabel: ' ($hint)'),
      ],
      style: style,
      recognizer: recognizer,
      mouseCursor: cursor,
    );
  }

  @override
  Widget build(BuildContext context) {
    final segments = wikiSegments(widget.body);
    final base = widget.style ?? Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.55);
    Widget markdown(String source) => MarkdownView(
      source,
      style: base,
      linkBuilder: _link,
      secretMark: secretMark,
      headingKey: _headingKey,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in segments)
          if (s.secret)
            Tooltip(
              message: 'GM only - hidden from players',
              child: Semantics(
                label: 'GM secret',
                container: true,
                child: Container(
                  key: const Key('wiki-secret'),
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  decoration: BoxDecoration(
                    color: GrimoireColors.accent.withValues(alpha: 0.1),
                    border: const Border(left: BorderSide(color: GrimoireColors.accent, width: 3)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: markdown(s.markdown),
                ),
              ),
            )
          else if (s.markdown.trim().isNotEmpty)
            markdown(s.markdown),
      ],
    );
  }
}

/// A `[[book:…]]`, `[[map:…]]` and the like: a card that opens the content,
/// or for a picture the picture itself.
class WikiEmbedCard extends ConsumerWidget {
  const WikiEmbedCard({super.key, required this.campaignId, required this.embed});

  final String campaignId;
  final WikiEmbed embed;

  LinkedResourceOut _resource(List<LinkedResourceOut>? linked, String name) {
    final kind = embed.kind == 'image' ? 'file' : embed.kind;
    return linked?.where((r) => r.resourceType == kind && r.resourceId == embed.id).firstOrNull ??
        LinkedResourceOut(
          resourceType: kind,
          resourceId: embed.id,
          name: name,
          isImage: embed.kind == 'image',
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final linked = ref.watch(campaignResourcesProvider(campaignId)).value;
    final fallbackName = switch (embed.kind) {
      'book' => 'Book',
      'map' => 'Map',
      'token' => 'Token',
      'audio' => 'Audio',
      'model' => 'Model',
      'image' => 'Image',
      _ => 'File',
    };
    var resource = _resource(linked, fallbackName);
    if (embed.kind == 'book') {
      final book = ref.watch(embeddedBookProvider(embed.id)).value;
      if (book != null) {
        resource = LinkedResourceOut(resourceType: 'book', resourceId: embed.id, name: book.title);
      }
    }
    if (embed.kind == 'image') return _image(context, ref, resource);
    final label = embed.page != null ? '${resource.name} - p. ${embed.page}' : resource.name;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: GrimoireColors.bgDeep,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: GrimoireColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          key: Key('embed-${embed.kind}-${embed.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _open(context, ref, resource),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(resourceIcon(resource.resourceType), size: 16, color: GrimoireColors.accent),
                const SizedBox(width: 8),
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, LinkedResourceOut r) async {
    if (embed.kind == 'book') {
      final page = embed.page;
      await context.push(
        '/read/${Uri.encodeComponent(embed.id)}${page != null ? '?page=$page' : ''}',
      );
      return;
    }
    await openResource(context, ref, campaignId, r);
  }

  Widget _image(BuildContext context, WidgetRef ref, LinkedResourceOut r) {
    final client = ref.watch(activeClientProvider);
    if (client == null) return const SizedBox.shrink();
    final image = GrimoireImage(
      'campaign/$campaignId/file/${embed.id}',
      () async => (await client.campaignFile(campaignId, embed.id)).bytes,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Tooltip(
        message: 'Open the image full screen',
        child: InkWell(
          key: Key('embed-image-${embed.id}'),
          onTap: () => openResource(context, ref, campaignId, r),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 420),
            child: Image(
              image: image,
              fit: BoxFit.contain,
              semanticLabel: r.name,
              errorBuilder: (_, _, _) => const Text(
                '[This picture could not be loaded]',
                style: TextStyle(color: GrimoireColors.textMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

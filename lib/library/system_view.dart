import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../widgets/async_body.dart';
import '../widgets/cover_tile.dart';
import '../widgets/images.dart';
import 'library_providers.dart';
import 'library_view.dart';

/// One game system: its description, any games inside it, and its books.
class SystemView extends ConsumerWidget {
  const SystemView({super.key, required this.systemId});

  final String systemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final system = ref.watch(systemProvider(systemId));
    return AsyncBody(
      value: system,
      onRetry: () => ref.invalidate(systemProvider(systemId)),
      data: (s) => _SystemBody(system: s),
    );
  }
}

class _SystemBody extends ConsumerWidget {
  const _SystemBody({required this.system});

  final SystemDetail system;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final firstPage = ref.watch(systemBooksPageProvider((systemId: system.id, page: 0)));
    final total = firstPage.value?.total ?? 0;
    final meta = [
      if (system.publishers.isNotEmpty) system.publishers.map((p) => p.name).join(', '),
      if (system.year != null) '${system.year}',
      if (system.edition.isNotEmpty) system.edition,
    ];
    final back = system.parentId == null
        ? (
            label: system.gameType == 'wargame' ? 'Armory' : 'Library',
            to: system.gameType == 'wargame' ? '/armory' : '/library',
          )
        : (
            label: system.parentName.isEmpty ? 'Back' : system.parentName,
            to: '/system/${Uri.encodeComponent(system.parentId!)}',
          );
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 28, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextButton.icon(
                  onPressed: () => context.go(back.to),
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: Text(back.label),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(system.name, style: text.headlineSmall),
                      if (meta.isNotEmpty)
                        Text(
                          meta.join(' · '),
                          style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                        ),
                      if ((system.description ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: _Description(system.description!.trim()),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (system.children.isNotEmpty) ...[
          _SectionHeader('Games', system.children.length),
          SliverToBoxAdapter(child: SystemGrid(systems: system.children, shrinkWrap: true)),
        ],
        _SectionHeader('Books', total),
        if (firstPage.hasError)
          SliverToBoxAdapter(
            child: ErrorMessage(
              error: firstPage.error!,
              onRetry: () =>
                  ref.invalidate(systemBooksPageProvider((systemId: system.id, page: 0))),
            ),
          )
        else if (firstPage.isLoading && total == 0)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
            sliver: SliverGrid.builder(
              gridDelegate: coverGridDelegate,
              itemCount: total,
              itemBuilder: (context, i) => _BookAt(systemId: system.id, index: i),
            ),
          ),
      ],
    );
  }
}

/// The book at [index] on a system's shelf, loading its page of the shelf when needed.
class _BookAt extends ConsumerWidget {
  const _BookAt({required this.systemId, required this.index});

  final String systemId;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(
      systemBooksPageProvider((systemId: systemId, page: index ~/ shelfPageSize)),
    );
    final books = page.value?.books;
    final at = index % shelfPageSize;
    if (books == null || at >= books.length) {
      return const DecoratedBox(decoration: BoxDecoration(color: GrimoireColors.card));
    }
    final book = books[at];
    final images = ref.watch(sourceImagesProvider);
    return CoverTile(
      key: ValueKey(book.id),
      title: book.title,
      subtitle: [
        if (book.category != null && book.category!.isNotEmpty) book.category!,
        if (book.pageCount != null) '${book.pageCount} pages',
      ].join(' · '),
      image: book.hasThumbnail == false
          ? null
          : images?.bookThumbnail(book.id, version: book.coverVersion),
      onTap: () => context.push('/read/${Uri.encodeComponent(book.id)}'),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 4),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(width: 8),
            Text('$count', style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted)),
          ],
        ),
      ),
    );
  }
}

class _Description extends StatefulWidget {
  const _Description(this.text);

  final String text;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(color: GrimoireColors.textDim);
    final long = widget.text.length > 360;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          style: style,
          maxLines: _open || !long ? null : 4,
          overflow: _open || !long ? null : TextOverflow.ellipsis,
        ),
        if (long)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => setState(() => _open = !_open),
            child: Text(_open ? 'Show less' : 'Show more'),
          ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../library/library_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/snippet_text.dart';
import '../widgets/compact.dart';

/// Full-text search across the open library's books.
class SearchView extends ConsumerStatefulWidget {
  const SearchView({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends ConsumerState<SearchView> {
  late final _field = TextEditingController(text: widget.initialQuery);
  late String _query = widget.initialQuery.trim();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit(String value) {
    final q = value.trim();
    setState(() => _query = q);
    context.go(q.isEmpty ? '/search' : '/search?q=${Uri.encodeQueryComponent(q)}');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pageInset(context), 20, pageInset(context), 12),
          child: TextField(
            key: const Key('search-field'),
            controller: _field,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Search every page in this library',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
            textInputAction: TextInputAction.search,
            onSubmitted: _submit,
          ),
        ),
        Expanded(
          child: _query.isEmpty
              ? const SizedBox.shrink()
              : AsyncBody(
                  value: ref.watch(searchProvider(_query)),
                  onRetry: () => ref.invalidate(searchProvider(_query)),
                  data: (r) => _Results(response: r),
                ),
        ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.response});

  final SearchResponse response;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final books = response.bookMatches;
    final pages = response.results;
    if (books.isEmpty && pages.isEmpty) {
      return Center(
        child: Text(
          'Nothing matches "${response.query}".',
          style: text.bodyLarge?.copyWith(color: GrimoireColors.textMuted),
        ),
      );
    }
    void open(String bookId, int page) =>
        context.push('/read/${Uri.encodeComponent(bookId)}?page=$page');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        if (books.isNotEmpty) ...[
          _Heading('Books', books.length),
          for (final b in books)
            ListTile(
              leading: const Icon(Icons.menu_book_outlined, size: 20),
              title: Text(b.title),
              subtitle: Text(
                [b.gameSystem, if (b.publisher.isNotEmpty) b.publisher].join(' · '),
                style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
              ),
              onTap: () => open(b.id, 1),
            ),
        ],
        if (pages.isNotEmpty) ...[
          _Heading('Pages', response.total),
          for (final hit in pages)
            ListTile(
              title: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: hit.title),
                    TextSpan(
                      text: '  p. ${hit.pageNumber} · ${hit.gameSystem}',
                      style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
                    ),
                  ],
                ),
              ),
              subtitle: SnippetText(
                hit.snippet,
                style: text.bodySmall?.copyWith(color: GrimoireColors.textDim),
              ),
              onTap: () => open(hit.id, hit.pageNumber),
            ),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        '$title  $count',
        style: text.titleSmall?.copyWith(color: GrimoireColors.textDim),
      ),
    );
  }
}

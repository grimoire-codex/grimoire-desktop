import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/app_host.dart';
import '../app/theme.dart';
import '../shell/library_switcher.dart';
import 'client_providers.dart';
import 'source.dart';
import 'sources_controller.dart';
import '../widgets/compact.dart';
import '../offline/disk_cache.dart';
import '../offline/offline_items.dart';

/// Manage libraries: rename, sign out of or remove each one, or add another.
class SourcesView extends ConsumerWidget {
  const SourcesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sourcesProvider).value;
    final text = Theme.of(context).textTheme;
    final phone = ref.watch(appHostProvider).phone;
    return ListView(
      padding: EdgeInsets.fromLTRB(pageInset(context), 20, pageInset(context), 28),
      children: [
        Row(
          children: [
            Text('Libraries', style: text.headlineSmall),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => context.go('/connect'),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add a library'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Each library keeps its own sign-in and books. Switch between them from the '
          'menu at the top of ${phone ? 'the More tab' : 'the sidebar'}.',
          style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 20),
        for (final source in state?.sources ?? const <Source>[])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _SourceCard(source: source, active: source.id == state?.activeId),
          ),
      ],
    );
  }
}

class _SourceCard extends ConsumerWidget {
  const _SourceCard({required this.source, required this.active});

  final Source source;
  final bool active;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final field = TextEditingController(text: source.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename library'),
        content: TextField(
          controller: field,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    field.dispose();
    if (name != null) await ref.read(sourcesProvider.notifier).rename(source.id, name);
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${source.name}?'),
        content: Text(
          source.kind == SourceKind.local
              ? "This removes the library and its catalog from this app. Your files aren't touched."
              : 'This signs out and removes the library and its downloads from this app. Nothing '
                    'on the server changes.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    if (source.kind == SourceKind.remote) {
      await ref.read(clientForSourceProvider(source.id)).logout();
      // Its files go too, without the list waiting on them.
      unawaited(ref.read(offlineItemsProvider.notifier).removeAll(source.id));
      unawaited(ref.read(diskCacheProvider).forget(source.id));
    }
    await ref.read(sourcesProvider.notifier).remove(source.id);
    ref.invalidate(clientForSourceProvider(source.id));
    if (source.kind == SourceKind.local) {
      await ref.read(appHostProvider).localLibraries?.discard(ref, source.id);
    }
    final left = ref.read(sourcesProvider).value?.sources.isEmpty ?? true;
    if (context.mounted && left) context.go('/welcome');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final who = source.username == null ? '' : ' as ${source.username}';
    final signedIn = source.isSignedIn
        ? 'Signed in$who${source.guest ? ' (guest)' : ''}'
        : 'Signed out';
    final where = source.kind == SourceKind.local
        ? ref.watch(appHostProvider).localLibraries?.describe(source) ?? ''
        : '${source.baseUrl} · $signedIn';
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: active ? GrimoireColors.accent : GrimoireColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: HeadingRow(
          heading: Row(
            children: [
              Icon(sourceIcon(source.kind), color: GrimoireColors.accent),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(source.name, style: text.titleMedium),
                    Text(where, style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          controls: [
            if (!active)
              TextButton(
                onPressed: () async {
                  await ref.read(sourcesProvider.notifier).select(source.id);
                  if (context.mounted) context.go('/library');
                },
                child: const Text('Open'),
              ),
            IconButton(
              tooltip: 'Rename',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _rename(context, ref),
            ),
            if (source.kind == SourceKind.remote && source.isSignedIn)
              IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout, size: 18),
                onPressed: () => ref.read(clientForSourceProvider(source.id)).logout(),
              ),
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () => _remove(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

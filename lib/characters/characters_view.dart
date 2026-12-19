import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'character_providers.dart';
import 'import/import_dialog.dart';
import 'portrait.dart';

/// The user's characters, then their parties' grouped by campaign.
class CharactersView extends ConsumerWidget {
  const CharactersView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final characters = ref.watch(charactersProvider);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
          child: Row(
            children: [
              Text('Characters', style: text.headlineSmall),
              const Spacer(),
              OutlinedButton.icon(
                key: const Key('import-character'),
                onPressed: () => importCharacter(context, ref),
                icon: const Icon(Icons.file_upload_outlined, size: 18),
                label: const Text('Import'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () =>
                    showDialog<void>(context: context, builder: (_) => const NewCharacterDialog()),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New character'),
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncBody(
            value: characters,
            onRetry: () => ref.invalidate(charactersProvider),
            data: (all) {
              final mine = all.where((c) => c.owned).toList();
              final party = <String, List<CharacterSummary>>{};
              for (final c in all.where((c) => !c.owned)) {
                party.putIfAbsent(c.campaignName ?? 'Party', () => []).add(c);
              }
              if (all.isEmpty) {
                return Center(
                  child: Text(
                    'No characters yet. Make one with "New character".',
                    style: text.bodyLarge?.copyWith(color: GrimoireColors.textMuted),
                  ),
                );
              }
              return CustomScrollView(
                slivers: [
                  if (mine.isNotEmpty) ..._section(context, 'Yours', mine),
                  for (final e in party.entries) ..._section(context, e.key, e.value),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _section(BuildContext context, String title, List<CharacterSummary> items) => [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(28, 12, 28, 8),
      sliver: SliverToBoxAdapter(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 200,
          mainAxisSpacing: 20,
          crossAxisSpacing: 16,
          childAspectRatio: 0.62,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => _CharacterCard(character: items[i]),
      ),
    ),
  ];
}

/// Opens the import dialog and then the character it made. When another
/// tool's file named things the installed content does not have, says which,
/// since they were kept as custom entries the player may want to check.
Future<void> importCharacter(BuildContext context, WidgetRef ref) async {
  final client = ref.read(activeClientProvider);
  if (client == null) return;
  final made = await showDialog<ImportResult>(
    context: context,
    builder: (_) =>
        ImportCharacterDialog(client: client, pickFile: ref.read(importFilePickerProvider)),
  );
  if (made == null || !context.mounted) return;
  ref.invalidate(charactersProvider);
  if (made.unmatched.isNotEmpty) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('import-unmatched'),
        title: Text(made.importerName.isEmpty ? 'Imported' : 'Imported with ${made.importerName}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'These matched nothing in the installed content, so they were kept as custom '
                'entries. Check them on the sheet:',
              ),
              const SizedBox(height: 8),
              for (final name in made.unmatched) Text('• $name'),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Open character'),
          ),
        ],
      ),
    );
  }
  if (context.mounted) context.go('/characters/${Uri.encodeComponent(made.id)}');
}

class _CharacterCard extends ConsumerWidget {
  const _CharacterCard({required this.character});

  final CharacterSummary character;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(activeClientProvider);
    final c = character;
    final text = Theme.of(context).textTheme;
    final image = client == null
        ? null
        : portraitImage(client, c.id, c.portraitPath, c.portraitVersion);
    return InkWell(
      onTap: () => context.go('/characters/${Uri.encodeComponent(c.id)}'),
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: GrimoireColors.border),
                borderRadius: BorderRadius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: FramedPortrait(image: image, crop: c.portraitCrop),
            ),
          ),
          const SizedBox(height: 6),
          Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyLarge),
          Text(
            [
              c.schemaName,
              if (c.campaignName != null) c.campaignName!,
              if (!isActiveStatus(c.status)) statusLabel(c.status),
            ].where((s) => s.isNotEmpty).join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Pick a sheet and a name; the new character opens straight away.
class NewCharacterDialog extends ConsumerStatefulWidget {
  const NewCharacterDialog({super.key});

  @override
  ConsumerState<NewCharacterDialog> createState() => _NewCharacterDialogState();
}

class _NewCharacterDialogState extends ConsumerState<NewCharacterDialog> {
  final _name = TextEditingController();
  String? _schema;
  String _campaign = '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final client = ref.read(activeClientProvider);
    if (client == null || _schema == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = _name.text.trim();
      final created = await client.createCharacter(
        _schema!,
        name: name.isEmpty ? null : name,
        campaignId: _campaign.isEmpty ? null : _campaign,
      );
      ref.invalidate(charactersProvider);
      if (!mounted) return;
      Navigator.pop(context);
      context.go('/characters/${Uri.encodeComponent(created.id)}');
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schemas = ref.watch(characterSchemasProvider);
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('New character'),
      content: SizedBox(
        width: 420,
        child: switch (schemas) {
          AsyncData(:final value) when value.isEmpty => Text(
            "No character sheets are installed on this server yet. Install one from Grimoire's "
            'Characters page, then come back.',
            style: text.bodyMedium?.copyWith(color: GrimoireColors.textDim),
          ),
          AsyncData(:final value) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                key: const Key('new-character-sheet'),
                initialValue: _schema,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sheet'),
                items: [
                  for (final s in value)
                    DropdownMenuItem(
                      value: s.schemaId,
                      child: Text(
                        s.system.isNotEmpty && s.system != s.name
                            ? '${s.name} (${s.system})'
                            : s.name,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _schema = v),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('new-character-name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                onSubmitted: (_) => _create(),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('new-character-campaign'),
                initialValue: _campaign,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Campaign (optional)',
                  helperText: "Everyone in the campaign can read this character's sheet.",
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('No campaign')),
                  for (final c
                      in ref.watch(placeableCampaignsProvider).value ?? const <CampaignOut>[])
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _campaign = v ?? ''),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: text.bodySmall?.copyWith(color: GrimoireColors.danger)),
              ],
            ],
          ),
          AsyncError(:final error) => ErrorMessage(error: error),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy || _schema == null ? null : _create,
          child: const Text('Create'),
        ),
      ],
    );
  }
}

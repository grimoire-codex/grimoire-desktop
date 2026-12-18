import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'character_providers.dart';
import 'choice_dialog.dart';
import 'portrait.dart';
import 'sheet/ast_sheet.dart';
import 'sheet/binding.dart';
import 'sheet/directives.dart';
import 'sheet/sheet_scope.dart';
import 'sheet_controller.dart';

/// One character's sheet, edited in place and saved as you go.
class CharacterView extends ConsumerStatefulWidget {
  const CharacterView({super.key, required this.characterId});

  final String characterId;

  @override
  ConsumerState<CharacterView> createState() => _CharacterViewState();
}

class _CharacterViewState extends ConsumerState<CharacterView> {
  SheetController? _controller;
  var _revision = 0;

  @override
  void initState() {
    super.initState();
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    _controller = SheetController(client: client, characterId: widget.characterId)
      ..addListener(() => setState(() => _revision++))
      ..load();
  }

  @override
  void dispose() {
    _controller?.dispose(); // sends anything unsaved
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c == null) return const SizedBox.shrink();
    if (c.loading && c.detail == null) return const Center(child: CircularProgressIndicator());
    if (c.loadError != null) return ErrorMessage(error: c.loadError!, onRetry: c.load);
    final d = c.detail!;
    final doc = c.document;
    final ast = doc?['layout_ast'];
    final choice = c.choices.firstOrNull;
    return SheetScope(
      controller: c,
      readOnly: !c.editable,
      revision: _revision,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(controller: c),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 16, 28, 40),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1240),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!c.editable)
                            const _Notice(
                              'You can view this character; only its owner can edit it.',
                            ),
                          if (c.pickError != null) _Notice(c.pickError!),
                          _Validators(controller: c),
                          if (d.schemaMissing || doc == null)
                            _RawValues(controller: c)
                          else if (ast is List && ast.isNotEmpty)
                            AstSheet(nodes: ast)
                          else
                            const SimpleSheet(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (choice != null) ...[
            const ModalBarrier(dismissible: false, color: Colors.black54),
            Center(
              child: ChoiceDialog(
                // A fresh dialog for each choice, so the next starts with nothing ticked.
                key: ValueKey('${choice.source}:${choice.target}:${c.choices.length}'),
                choice: choice,
                have: switch (c.data[choice.target]) {
                  final List<Object?> list => list,
                  _ => const [],
                },
                optionLabels: _optionLabels(c.fieldDef(choice.target)),
                sourceLabel: labelOf(c.fieldDef(choice.source), choice.source),
                onConfirm: c.confirmChoice,
                onSkip: c.skipChoice,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Map<String, String> _optionLabels(Json? def) => {
    for (final o in (def?['options'] as List?) ?? const [])
      if (o is Map) jsString(o['value']): '${o['label'] ?? o['value']}',
  };
}

class _Header extends ConsumerWidget {
  const _Header({required this.controller});

  final SheetController controller;

  Future<void> _rename(BuildContext context) async {
    final field = TextEditingController(text: controller.detail!.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename character'),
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
    if (name == null) return;
    try {
      await controller.rename(name);
    } on GrimoireException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
  }

  Future<void> _export(BuildContext context) async {
    final d = controller.detail!;
    final location = await file_selector.getSaveLocation(
      suggestedName: '${d.name.replaceAll(RegExp(r'[/\\:]'), '-')}.grimoire-character.json',
    );
    if (location == null) return;
    try {
      final export = await controller.client.exportCharacter(d.id);
      await File(location.path).writeAsString(const JsonEncoder.withIndent('  ').convert(export));
    } on Exception catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export failed: ${describeError(e)}')));
      }
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final d = controller.detail!;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${d.name}?'),
        content: const Text('This deletes the character from the server for good.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GrimoireColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await controller.client.deleteCharacter(d.id);
      ref.invalidate(charactersProvider);
      if (context.mounted) context.go('/characters');
    } on GrimoireException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = controller.detail!;
    final text = Theme.of(context).textTheme;
    final meta = [
      if (d.schemaName.isNotEmpty) d.schemaName,
      if (d.campaignName != null && d.campaignName!.isNotEmpty) d.campaignName!,
      if (!d.owned && d.ownerName.isNotEmpty) 'played by ${d.ownerName}',
      if (d.status != 'active') d.status,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Characters',
            onPressed: () => context.go('/characters'),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 54, height: 72, child: CharacterPortrait(controller: controller)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: d.editable ? () => _rename(context) : null,
                  child: Text(d.name, style: text.headlineSmall, overflow: TextOverflow.ellipsis),
                ),
                Text(
                  meta.join(' · '),
                  style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          _SaveStatus(controller: controller),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => switch (v) {
              'rename' => _rename(context),
              'export' => _export(context),
              'delete' => _delete(context, ref),
              _ => null,
            },
            itemBuilder: (_) => [
              if (d.editable) const PopupMenuItem(value: 'rename', child: Text('Rename…')),
              const PopupMenuItem(value: 'export', child: Text('Export…')),
              if (d.owned) const PopupMenuItem(value: 'delete', child: Text('Delete…')),
            ],
          ),
        ],
      ),
    );
  }
}

class _SaveStatus extends StatelessWidget {
  const _SaveStatus({required this.controller});

  final SheetController controller;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final (icon, label, color) = switch (controller.saveState) {
      SaveState.saved => (Icons.cloud_done_outlined, 'Saved', GrimoireColors.textMuted),
      SaveState.pending ||
      SaveState.saving => (Icons.cloud_upload_outlined, 'Saving…', GrimoireColors.textMuted),
      SaveState.retrying => (
        Icons.cloud_off_outlined,
        'Not saved yet - retrying',
        GrimoireColors.accent,
      ),
      SaveState.failed => (Icons.error_outline, "Couldn't save", GrimoireColors.danger),
    };
    if (!controller.editable) return const SizedBox.shrink();
    return Tooltip(
      message: controller.saveError ?? label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              key: const Key('save-status'),
              style: style?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _Validators extends StatelessWidget {
  const _Validators({required this.controller});

  final SheetController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.document == null) return const SizedBox.shrink();
    final fired = [...controller.sheet.validators()]
      ..sort((a, b) => (b.isError ? 1 : 0) - (a.isError ? 1 : 0));
    if (fired.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final v in fired)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(
                    v.isError ? Icons.error_outline : Icons.warning_amber_outlined,
                    size: 16,
                    color: v.isError ? GrimoireColors.danger : GrimoireColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(v.message.isEmpty ? v.rule : v.message)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
    ),
  );
}

/// A character whose sheet is gone (uninstalled): its stored values, read-only.
class _RawValues extends StatelessWidget {
  const _RawValues({required this.controller});

  final SheetController controller;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final entries = controller.data.entries.where((e) => !e.key.startsWith('_')).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "This character's sheet (${controller.detail!.schemaRef}) isn't installed any more, "
          'so its values are shown as they are stored.',
          style: text.bodyMedium?.copyWith(color: GrimoireColors.textMuted),
        ),
        const SizedBox(height: 12),
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 200, child: Text(e.key, style: text.labelMedium)),
                Expanded(child: Text(displayValue(e.value))),
              ],
            ),
          ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import '../widgets/pick_image.dart';
import 'campaign_providers.dart';
import 'resource_picker.dart';

const _none = '';
const _typed = '__typed__';

/// New campaign, or the details of [campaign]: name, description, system, and
/// for a group campaign what its GM is called. Pops with the saved campaign.
///
/// A new campaign can be given a banner, and a GM or admin can make it a group
/// campaign they run for players. A second step picks the library resources it
/// starts with, its system's core books ticked.
class CampaignEditor extends ConsumerStatefulWidget {
  const CampaignEditor({super.key, this.campaign, this.canRunGroups = false, this.onDelete});

  final CampaignOut? campaign;

  /// Whether the user may make a group campaign: GMs and admins.
  final bool canRunGroups;

  /// Offered as Delete when editing; the dialog closes first.
  final VoidCallback? onDelete;

  @override
  ConsumerState<CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends ConsumerState<CampaignEditor> {
  late final _name = TextEditingController(text: widget.campaign?.name ?? '');
  late final _description = TextEditingController(text: widget.campaign?.description ?? '');
  late final _gmTitle = TextEditingController(text: widget.campaign?.gmTitle ?? 'Game Master');
  late final _systemName = TextEditingController(
    text: switch (systemChoiceOf(widget.campaign)) {
      TypedSystem(:final name) => name,
      _ => '',
    },
  );
  late String _system = switch (systemChoiceOf(widget.campaign)) {
    NoSystem() => _none,
    LibrarySystem(:final id) => id,
    TypedSystem() => _typed,
  };
  bool _group = false;
  Upload? _banner;

  /// A new campaign's step: 0 its details, 1 the resources it starts with.
  int _step = 0;
  var _picked = <PickedResource>[];
  bool _busy = false;
  String? _error;

  bool get _editing => widget.campaign != null;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _gmTitle.dispose();
    _systemName.dispose();
    super.dispose();
  }

  SystemChoice get _choice => switch (_system) {
    _none => const NoSystem(),
    _typed => TypedSystem(_systemName.text),
    final id => LibrarySystem(id),
  };

  /// From a new campaign's details to its resources, once it has a name.
  void _next() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Give the campaign a name.');
      return;
    }
    setState(() {
      _error = null;
      _step = 1;
    });
  }

  Future<void> _save() async {
    final client = ref.read(activeClientProvider);
    if (client == null) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the campaign a name.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final system = systemFields(_choice);
    final gmTitle = _gmTitle.text.trim().isEmpty ? 'Game Master' : _gmTitle.text.trim();
    try {
      final CampaignOut saved;
      if (_editing) {
        saved = await client.updateCampaign(
          widget.campaign!.id,
          CampaignUpdate(
            name: name,
            description: _description.text,
            gmTitle: gmTitle,
            systemId: system.systemId,
            systemName: system.systemName,
          ),
        );
      } else {
        var made = await client.createCampaign(
          CampaignCreate(
            name: name,
            description: _description.text,
            gmTitle: gmTitle,
            isGmCampaign: _group,
            // A new campaign has nothing to clear, so empty means "not set".
            systemId: system.systemId.isEmpty ? null : system.systemId,
            systemName: system.systemName.isEmpty ? null : system.systemName,
            resources: _picked.isEmpty ? null : [for (final p in _picked) p.toInput()],
          ),
        );
        if (_banner != null) {
          try {
            await client.uploadCampaignBanner(made.id, _banner!);
            made = await client.campaign(made.id);
          } on GrimoireException {
            // The campaign exists; a banner can be added on its page.
          }
        }
        saved = made;
      }
      if (mounted) Navigator.pop(context, saved);
    } on GrimoireException catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hint = text.bodySmall?.copyWith(color: GrimoireColors.textMuted);
    final systems = ref.watch(playableSystemsProvider).value ?? const <SystemSummary>[];
    final showGmTitle = _group || widget.campaign?.isGmCampaign == true;
    // The current system stays choosable even when the list has not loaded or leaves it out.
    final known = {_none, _typed, for (final s in systems) s.id};
    if (!_editing && _step == 1) return _resourcesStep(context, systems);
    return AlertDialog(
      title: Text(_editing ? 'Edit campaign' : 'New campaign'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('campaign-name'),
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('campaign-description'),
                controller: _description,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  helperText: 'Markdown works here: **bold**, *italic*, lists and links.',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('campaign-system'),
                initialValue: _system,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Game system'),
                items: [
                  const DropdownMenuItem(value: _none, child: Text('None')),
                  const DropdownMenuItem(value: _typed, child: Text('Not in the library…')),
                  if (!known.contains(_system))
                    DropdownMenuItem(
                      value: _system,
                      child: Text(widget.campaign?.systemDisplayName ?? _system),
                    ),
                  for (final s in systems) DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _system = v ?? _none),
              ),
              if (_system == _typed) ...[
                const SizedBox(height: 8),
                TextField(
                  key: const Key('campaign-system-name'),
                  controller: _systemName,
                  decoration: const InputDecoration(labelText: "The system's name"),
                ),
              ],
              if (!_editing) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton.icon(
                      key: const Key('campaign-banner'),
                      onPressed: () async {
                        final picked = await ref.read(imagePickerProvider)();
                        if (picked != null) setState(() => _banner = picked);
                      },
                      icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                      label: Text(_banner?.filename ?? 'Choose a banner'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Best at 1600 × 800.', style: hint)),
                  ],
                ),
              ],
              if (!_editing && widget.canRunGroups) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  key: const Key('campaign-group'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _group,
                  onChanged: (v) => setState(() => _group = v ?? false),
                  title: const Text('I run this for players'),
                  subtitle: Text(
                    'A group campaign: invite players, keep a schedule, and share notes and '
                    'resources with the table.',
                    style: hint,
                  ),
                ),
              ],
              if (showGmTitle) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('campaign-gm-title'),
                  controller: _gmTitle,
                  decoration: const InputDecoration(
                    labelText: 'What the GM is called',
                    helperText: 'Game Master, Dungeon Master, Keeper, Storyteller…',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('campaign-error'),
                  style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_editing && widget.onDelete != null)
          TextButton.icon(
            key: const Key('campaign-delete'),
            onPressed: _busy
                ? null
                : () {
                    Navigator.pop(context);
                    widget.onDelete!();
                  },
            icon: const Icon(Icons.delete_outline, size: 18, color: GrimoireColors.danger),
            label: const Text('Delete', style: TextStyle(color: GrimoireColors.danger)),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        if (_editing)
          FilledButton(
            key: const Key('campaign-save'),
            onPressed: _busy ? null : _save,
            child: const Text('Save'),
          )
        else
          FilledButton(
            key: const Key('campaign-next'),
            onPressed: _next,
            child: const Text('Next'),
          ),
      ],
    );
  }

  Widget _resourcesStep(BuildContext context, List<SystemSummary> systems) {
    final text = Theme.of(context).textTheme;
    final systemId = switch (_choice) {
      LibrarySystem(:final id) => id,
      _ => null,
    };
    final systemName = systems.where((s) => s.id == systemId).firstOrNull?.name ?? '';
    return AlertDialog(
      title: const Text('New campaign: resources'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                systemId == null
                    ? 'Optional: start with books, maps, tokens and audio from the library. '
                          'You can link more from the campaign page.'
                    : 'Optional: start with books, maps, tokens and audio from the library. '
                          "$systemName's core books are ticked for you.",
                style: text.bodySmall?.copyWith(color: GrimoireColors.textMuted),
              ),
              const SizedBox(height: 12),
              ResourcePicker(
                picked: _picked,
                onChanged: (next) => setState(() => _picked = next),
                systemId: systemId,
                pinSystem: systemName,
                preselectCore: true,
                showVisibility: _group,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('campaign-error'),
                  style: text.bodySmall?.copyWith(color: GrimoireColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          key: const Key('campaign-back'),
          onPressed: _busy ? null : () => setState(() => _step = 0),
          icon: const Icon(Icons.chevron_left, size: 18),
          label: const Text('Back'),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('campaign-save'),
          onPressed: _busy ? null : _save,
          child: Text(_picked.isEmpty ? 'Create' : 'Create with ${_picked.length}'),
        ),
      ],
    );
  }
}

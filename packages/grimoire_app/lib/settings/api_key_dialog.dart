import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'settings_common.dart';

/// Makes an API key or edits one: its name, when it expires, and its level
/// for each area. Pops with the new key's secret when one was made.
class ApiKeyDialog extends ConsumerStatefulWidget {
  const ApiKeyDialog({super.key, required this.permissions, this.editing});

  final List<ApiKeyPermissionOut> permissions;
  final ApiKeyOut? editing;

  @override
  ConsumerState<ApiKeyDialog> createState() => _ApiKeyDialogState();
}

/// The expiry choice that leaves an edited key's as it is.
const _keep = -1;

class _ApiKeyDialogState extends ConsumerState<ApiKeyDialog> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final Map<String, String> _levels = {...?widget.editing?.permissions};
  // Editing keeps the expiry; a new key lasts 90 days, as on the web.
  late int? _expiry = widget.editing != null ? _keep : 90;
  String _filter = '';
  late final Set<String> _open = {
    for (final p in widget.permissions)
      if (levelRank(_levels[p.id]) > 0) p.group,
  };
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _setLevel(String id, String level) => setState(() => _levels[id] = level);

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the key a name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final client = ref.read(activeClientProvider)!;
    final permissions = storedLevels(_levels);
    try {
      final editing = widget.editing;
      if (editing == null) {
        final made = await client.createApiKey(
          ApiKeyCreate(
            name: name,
            permissions: permissions,
            expiresAt: expiryAfter(_expiry, DateTime.now()),
          ),
        );
        if (mounted) Navigator.pop(context, made);
      } else {
        await client.updateApiKey(
          editing.id,
          ApiKeyUpdate(
            name: name,
            permissions: permissions,
            expiresAt: _expiry == _keep ? null : expiryAfter(_expiry, DateTime.now()),
          ),
          neverExpires: _expiry == null,
        );
        if (mounted) Navigator.pop(context);
      }
    } on GrimoireException catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _saving = false;
        });
      }
    }
  }

  Widget _levelPicker(String id, List<String> levels, String value, {String? floor}) =>
      SegmentedButton<String>(
        key: Key('level-$id'),
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          for (final l in levels)
            ButtonSegment(
              value: l,
              label: Text(apiKeyLevels[l] ?? l, style: const TextStyle(fontSize: 12)),
              // A level below All permissions' floor can't be picked.
              enabled: floor == null || levelRank(l) >= levelRank(floor),
            ),
        ],
        selected: {value},
        onSelectionChanged: (s) => _setLevel(id, s.first),
      );

  Widget _row(ApiKeyPermissionOut p) {
    final floor = _levels[allPermissions] ?? 'none';
    return Padding(
      key: Key('perm-${p.id}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(permissionLabel(p.id)),
                Text(
                  p.description,
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _levelPicker(p.id, p.levels, effectiveLevel(_levels, p), floor: floor),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final q = _filter.toLowerCase();
    final shown = [
      for (final p in widget.permissions)
        if (q.isEmpty ||
            '${permissionLabel(p.id)} ${p.description} ${p.id}'.toLowerCase().contains(q))
          p,
    ];
    final groups = <String, List<ApiKeyPermissionOut>>{};
    for (final p in shown) {
      (groups[p.group.isEmpty ? 'other' : p.group] ??= []).add(p);
    }
    final keepLabel = editing == null
        ? null
        : whenText(editing.expiresAt) == null
        ? 'Keep as it is (never)'
        : 'Keep as it is (${whenText(editing.expiresAt)})';
    return AlertDialog(
      key: const Key('key-dialog'),
      title: Text(editing == null ? 'Create API key' : 'Edit API key'),
      content: SizedBox(
        width: 640,
        height: 560,
        // One list, so a long error or narrow window scrolls rather than overflows.
        child: ListView(
          key: const Key('key-dialog-body'),
          children: [
            TextField(
              key: const Key('key-name'),
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Homepage widget',
              ),
            ),
            SettingsError(_error),
            const SizedBox(height: 10),
            // Its own line: the "keep" label carries a date, whose width varies.
            DropdownButtonFormField<int?>(
              key: const Key('key-expiry'),
              initialValue: _expiry,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Expires'),
              items: [
                if (keepLabel != null)
                  DropdownMenuItem(
                    value: _keep,
                    child: Text(keepLabel, overflow: TextOverflow.ellipsis),
                  ),
                for (final d in keyLifetimes)
                  DropdownMenuItem(value: d, child: Text(lifetimeLabel(d))),
              ],
              onChanged: (v) => setState(() => _expiry = v),
            ),
            const SizedBox(height: 14),
            const Text('Permissions', style: TextStyle(fontWeight: FontWeight.w600)),
            const Text(
              'Read allows viewing; Read and write also allows changes. Anything left at No '
              'access is refused.',
              style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                border: Border.all(color: GrimoireColors.accent.withValues(alpha: 0.5)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('All permissions', style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          'Every area at once, including any added in future versions.',
                          style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  _levelPicker(
                    allPermissions,
                    apiKeyLevels.keys.toList(),
                    _levels[allPermissions] ?? 'none',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('key-filter'),
              decoration: const InputDecoration(
                hintText: 'Filter permissions',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _filter = v.trim()),
            ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No permissions match "$_filter"',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GrimoireColors.textMuted),
                ),
              ),
            for (final MapEntry(key: group, value: perms) in groups.entries)
              ExpansionTile(
                key: Key('perm-group-$group'),
                initiallyExpanded: _open.contains(group) || q.isNotEmpty,
                onExpansionChanged: (open) => open ? _open.add(group) : _open.remove(group),
                tilePadding: EdgeInsets.zero,
                title: Text(permissionGroups[group] ?? group),
                subtitle: Text(
                  '${perms.where((p) => levelRank(effectiveLevel(_levels, p)) > 0).length} '
                  'of ${perms.length} with access',
                  style: const TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
                ),
                children: [for (final p in perms) _row(p)],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('key-save'),
          onPressed: _saving ? null : _save,
          child: Text(editing == null ? 'Create key' : 'Save'),
        ),
      ],
    );
  }
}

/// A new key's secret, shown this once, with how to use it.
class ApiKeyReveal extends StatelessWidget {
  const ApiKeyReveal({super.key, required this.secret, required this.server, required this.mcp});

  final ApiKeyWithSecret secret;
  final String server;
  final bool mcp;

  Widget _code(BuildContext context, String key, String text, String copied) => Row(
    children: [
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: GrimoireColors.input,
            borderRadius: BorderRadius.circular(6),
          ),
          child: SelectableText(
            text,
            key: Key(key),
            style: const TextStyle(fontFamily: 'Menlo', fontSize: 12),
          ),
        ),
      ),
      IconButton(
        key: Key('$key-copy'),
        tooltip: 'Copy',
        onPressed: () => copyText(context, text, what: copied),
        icon: const Icon(Icons.copy, size: 18),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final key = secret.key;
    return AlertDialog(
      key: const Key('key-reveal'),
      title: Text('Your new key for "${secret.apiKey.name}"'),
      content: SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Copy this key now - you won\'t be able to see it again. If you lose it, '
              'regenerate it.',
              style: TextStyle(color: Color(0xFFC8860A)),
            ),
            const SizedBox(height: 10),
            _code(context, 'reveal-key', key, 'Key copied.'),
            const SizedBox(height: 14),
            const Text('Example request:'),
            const SizedBox(height: 4),
            _code(
              context,
              'reveal-example',
              'curl -H "X-API-Key: $key" $server/api/stats',
              'Copied.',
            ),
            if (mcp) ...[
              const SizedBox(height: 14),
              const Text('Connect an AI assistant (Claude Code):'),
              const SizedBox(height: 4),
              _code(
                context,
                'reveal-mcp',
                'claude mcp add --transport http grimoire $server/mcp --header "X-API-Key: $key"',
                'Copied.',
              ),
              const Text(
                'The key needs at least Read on Search for this.',
                style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          key: const Key('reveal-done'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

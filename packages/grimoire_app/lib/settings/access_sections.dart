import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';
import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../widgets/async_body.dart';
import 'folder_picker.dart';
import 'server_settings.dart';
import 'settings_common.dart';
import '../widgets/compact.dart';

/// Whole categories kept to GMs or admins: the default for every book in one,
/// which a book or its system can still change either way.
class CategoryAccessSection extends ConsumerStatefulWidget {
  const CategoryAccessSection({super.key});

  @override
  ConsumerState<CategoryAccessSection> createState() => _CategoryAccessSectionState();
}

class _CategoryAccessSectionState extends ConsumerState<CategoryAccessSection> {
  /// The level being saved, shown until the server answers.
  ({String category, String level})? _pending;
  String? _saved;
  String? _error;

  Future<void> _set(Map<String, Object?> stored, String category, String level) async {
    if (_pending != null) return;
    setState(() {
      _pending = (category: category, level: level);
      _saved = null;
      _error = null;
    });
    final error = await ref.read(serverSettingsProvider.notifier).save({
      'restricted_categories': withCategoryLevel(stored, category, level),
    });
    if (!mounted) return;
    setState(() {
      _pending = null;
      _error = error;
      _saved = error == null ? category : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(serverSettingsProvider);
    return SettingsSection(
      key: const Key('section-category-access'),
      title: 'Category restrictions',
      description:
          'Restrict whole categories across the library. This is the default for every book in '
          'the category: a book or its system can still change it either way.',
      child: AsyncBody(
        value: settings,
        onRetry: () => ref.invalidate(serverSettingsProvider),
        data: (s) {
          final stored = s.restrictedCategories;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in restrictableCategories(stored))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(categoryLabel(c))),
                      if (_pending?.category == c)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else if (_saved == c)
                        const Padding(padding: EdgeInsets.only(right: 10), child: SavedMark()),
                      SizedBox(
                        width: isCompact(context) ? 150 : 220,
                        child: DropdownButton<String>(
                          key: Key('category-$c'),
                          isExpanded: true,
                          value: _pending?.category == c
                              ? _pending!.level
                              : categoryLevel(stored, c),
                          items: [
                            for (final e in categoryLevels.entries)
                              DropdownMenuItem(value: e.key, child: Text(e.value)),
                          ],
                          onChanged: _pending != null
                              ? null
                              : (level) {
                                  if (level != null && level != categoryLevel(stored, c)) {
                                    _set(stored, c, level);
                                  }
                                },
                        ),
                      ),
                    ],
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Not saved - $_error',
                    key: const Key('category-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
                ),
              const SizedBox(height: 10),
              const Text(
                'Core rulebooks and character sheets can\'t be restricted. Restricted books are '
                'hidden entirely from people without access, in search and downloads too.',
                style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The folders whose books only GMs or admins can see, as the admin changes them.
class FolderRulesController extends AsyncNotifier<List<FolderAccessRuleOut>> {
  @override
  Future<List<FolderAccessRuleOut>> build() =>
      ref.watch(activeClientProvider)!.folderRestrictions();

  /// Restricts [path] to [level]; a readable error, or null once saved.
  Future<String?> restrict(String path, String level) async {
    try {
      final rule = await ref.read(activeClientProvider)!.restrictFolder(path, level);
      if (!ref.mounted) return null;
      // The server spells the path as the folder is on disk.
      state = AsyncData(
        [...?state.value?.where((r) => r.path != rule.path && r.path != path), rule]
          ..sort((a, b) => a.path.compareTo(b.path)),
      );
      return null;
    } on GrimoireException catch (e) {
      return refusal(e);
    }
  }

  Future<String?> lift(String path) async {
    try {
      await ref.read(activeClientProvider)!.liftFolderRestriction(path);
      if (!ref.mounted) return null;
      state = AsyncData([...?state.value?.where((r) => r.path != path)]);
      return null;
    } on GrimoireException catch (e) {
      return refusal(e);
    }
  }
}

final folderRulesProvider =
    AsyncNotifierProvider.autoDispose<FolderRulesController, List<FolderAccessRuleOut>>(
      FolderRulesController.new,
    );

/// Folders whose books only GMs or admins see: a GM's guide filed with the
/// core books, say, without restricting the core category everyone needs.
class FolderAccessSection extends ConsumerStatefulWidget {
  const FolderAccessSection({super.key});

  @override
  ConsumerState<FolderAccessSection> createState() => _FolderAccessSectionState();
}

class _FolderAccessSectionState extends ConsumerState<FolderAccessSection> {
  String? _busy;
  String? _error;

  FolderRulesController get _rules => ref.read(folderRulesProvider.notifier);

  Future<void> _run(String path, Future<String?> Function() action, String done) async {
    setState(() {
      _busy = path;
      _error = null;
    });
    final error = await action();
    if (!mounted) return;
    setState(() {
      _busy = null;
      _error = error;
    });
    if (error == null) settingsTell(context, done);
  }

  Future<void> _add() async {
    final picked = await showDialog<({String path, String level})>(
      context: context,
      builder: (_) => const FolderPickerDialog(),
    );
    if (picked == null || !mounted) return;
    await _run(
      picked.path,
      () => _rules.restrict(picked.path, picked.level),
      '${picked.path} is now ${folderLevels[picked.level]!.toLowerCase()}.',
    );
  }

  Future<void> _lift(FolderAccessRuleOut rule) async {
    if (!await confirmAction(
      context,
      title: 'Lift folder restriction',
      message:
          'Lift the restriction on ${rule.path}? Its books become visible to everyone again, '
          'unless the book, its system or its category restricts them.',
      action: 'Lift restriction',
    )) {
      return;
    }
    await _run(rule.path, () => _rules.lift(rule.path), 'Lifted the restriction on ${rule.path}.');
  }

  Widget _chip(String text, {Color color = GrimoireColors.textMuted}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.6)),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: color)),
  );

  Widget _row(FolderAccessRuleOut rule) => Container(
    key: Key('folder-rule-${rule.path}'),
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
    decoration: BoxDecoration(
      color: GrimoireColors.card,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: GrimoireColors.border),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rule.path, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  _chip(rule.books == 1 ? '1 book' : '${rule.books} books'),
                  if (!rule.exists)
                    Tooltip(
                      message:
                          'This folder was renamed or removed outside Grimoire, so the '
                          'restriction no longer covers any books.',
                      child: _chip('Folder not found', color: GrimoireColors.warning),
                    ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButton<String>(
            key: Key('folder-level-${rule.path}'),
            isExpanded: true,
            value: folderLevels.containsKey(rule.level) ? rule.level : null,
            items: [
              for (final e in folderLevels.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: _busy != null
                ? null
                : (level) {
                    if (level == null || level == rule.level) return;
                    _run(
                      rule.path,
                      () => _rules.restrict(rule.path, level),
                      '${rule.path} is now ${folderLevels[level]!.toLowerCase()}.',
                    );
                  },
          ),
        ),
        IconButton(
          key: Key('lift-folder-${rule.path}'),
          tooltip: 'Lift the restriction',
          onPressed: _busy != null ? null : () => _lift(rule),
          icon: const Icon(Icons.delete_outline, size: 19),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rules = ref.watch(folderRulesProvider);
    return SettingsSection(
      key: const Key('section-folder-access'),
      title: 'Folder restrictions',
      description:
          'Restrict every book beneath a folder, such as the GM\'s guides kept with a system\'s '
          'core books. A folder only adds a restriction: its books get the stricter of the '
          'folder\'s level and their system\'s or category\'s. To share one anyway, set that '
          'book\'s own level.',
      child: AsyncBody(
        value: rules,
        onRetry: () => ref.invalidate(folderRulesProvider),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'No folders are restricted.',
                  style: TextStyle(color: GrimoireColors.textMuted),
                ),
              ),
            for (final r in list) _row(r),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              key: const Key('restrict-folder'),
              onPressed: _busy != null ? null : _add,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Restrict a folder'),
            ),
            SettingsError(_error),
          ],
        ),
      ),
    );
  }
}

/// Files GMs attach to campaigns: whether they may, and how much.
///
/// Read from the UI settings, not the admin's: the full settings answer
/// leaves these three out.
class CampaignUploadsSection extends ConsumerStatefulWidget {
  const CampaignUploadsSection({super.key});

  @override
  ConsumerState<CampaignUploadsSection> createState() => _CampaignUploadsSectionState();
}

class _CampaignUploadsSectionState extends ConsumerState<CampaignUploadsSection> {
  final _perFile = TextEditingController();
  final _perCampaign = TextEditingController();
  final _perFileFocus = FocusNode();
  final _perCampaignFocus = FocusNode();
  bool? _pendingOff;
  String? _saving;
  String? _saved;
  String? _error;
  UISettingsResponse? _shown;

  static const _fileKey = 'campaign_upload_max_file_mb';
  static const _totalKey = 'campaign_upload_max_total_mb';

  @override
  void initState() {
    super.initState();
    _perFileFocus.addListener(() {
      if (!_perFileFocus.hasFocus) _saveLimit(_fileKey, _perFile);
    });
    _perCampaignFocus.addListener(() {
      if (!_perCampaignFocus.hasFocus) _saveLimit(_totalKey, _perCampaign);
    });
  }

  @override
  void dispose() {
    _perFile.dispose();
    _perCampaign.dispose();
    _perFileFocus.dispose();
    _perCampaignFocus.dispose();
    super.dispose();
  }

  int _stored(String key) => switch (key) {
    _fileKey => _shown?.campaignUploadMaxFileMb ?? 0,
    _ => _shown?.campaignUploadMaxTotalMb ?? 0,
  };

  void _mark() => ref
      .read(settingsDirtyProvider.notifier)
      .mark(
        'campaign-uploads',
        _perFile.text.trim() != '${_stored(_fileKey)}' ||
            _perCampaign.text.trim() != '${_stored(_totalKey)}',
      );

  Future<String?> _save(Map<String, Object?> changes) =>
      ref.read(serverSettingsProvider.notifier).save(changes);

  Future<void> _setOff(bool off) async {
    setState(() {
      _pendingOff = off;
      _error = null;
      _saved = null;
    });
    final error = await _save({'campaign_uploads_disabled': off});
    if (!mounted) return;
    // Held until the UI settings reload, so the switch doesn't flick back.
    if (error == null) await ref.read(uiSettingsProvider.future).catchError((_) => _shown!);
    if (!mounted) return;
    setState(() {
      _pendingOff = null;
      _error = error;
      _saved = error == null ? 'off' : null;
    });
  }

  Future<void> _saveLimit(String key, TextEditingController field) async {
    // Return saves, and so does the box losing focus after it: once is enough.
    if (!mounted || _shown == null || _saving != null) return;
    final text = field.text.trim();
    final value = int.tryParse(text.isEmpty ? '0' : text);
    if (value == _stored(key) && text == '${_stored(key)}') return;
    if (value == null || value < 0) {
      setState(() => _error = 'Use a whole number of megabytes, or 0 for no limit.');
      return;
    }
    setState(() {
      _saving = key;
      _saved = null;
      _error = null;
    });
    final error = await _save({key: value});
    if (!mounted) return;
    if (error == null) {
      final fresh = await ref.read(uiSettingsProvider.future).catchError((_) => _shown!);
      if (!mounted) return;
      _shown = fresh;
      field.text = '${_stored(key)}';
    } else {
      // Back to the value in force: the page never shows one that isn't.
      field.text = '${_stored(key)}';
    }
    _mark();
    setState(() {
      _saving = null;
      _error = error;
      _saved = error == null ? key : null;
    });
  }

  Widget _limit(String key, TextEditingController field, FocusNode focus, String label) => Row(
    children: [
      SizedBox(
        width: 90,
        child: TextField(
          key: Key('limit-$key'),
          controller: field,
          focusNode: focus,
          enabled: _saving == null,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(isDense: true),
          onChanged: (_) => _mark(),
          onSubmitted: (_) => _saveLimit(key, field),
        ),
      ),
      const SizedBox(width: 12),
      Flexible(child: Text(label)),
      const SizedBox(width: 10),
      if (_saving == key)
        const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
      else if (_saved == key)
        const SavedMark(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(uiSettingsProvider);
    return SettingsSection(
      key: const Key('section-campaign-uploads'),
      title: 'Campaign uploads',
      description:
          'Files GMs upload to their campaigns. You, as an admin, are not held to these limits.',
      child: AsyncBody(
        value: ui,
        onRetry: () => ref.invalidate(uiSettingsProvider),
        data: (u) {
          if (!identical(u, _shown)) {
            final first = _shown == null;
            final old = _shown;
            _shown = u;
            // A reload replaces a field only where it still holds the old value.
            if (first || _perFile.text == '${old?.campaignUploadMaxFileMb}') {
              _perFile.text = '${u.campaignUploadMaxFileMb}';
            }
            if (first || _perCampaign.text == '${old?.campaignUploadMaxTotalMb}') {
              _perCampaign.text = '${u.campaignUploadMaxTotalMb}';
            }
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                key: const Key('switch-campaign_uploads_disabled'),
                contentPadding: EdgeInsets.zero,
                title: Row(
                  children: [
                    const Flexible(child: Text('Turn off campaign file uploads for non-admins')),
                    if (_pendingOff != null) ...[
                      const SizedBox(width: 10),
                      const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ] else if (_saved == 'off') ...[
                      const SizedBox(width: 10),
                      const SavedMark(),
                    ],
                  ],
                ),
                value: _pendingOff ?? u.campaignUploadsDisabled,
                onChanged: _pendingOff != null ? null : _setOff,
              ),
              const SizedBox(height: 8),
              _limit(_fileKey, _perFile, _perFileFocus, 'Largest file, in MB (0 for no limit)'),
              const SizedBox(height: 8),
              _limit(
                _totalKey,
                _perCampaign,
                _perCampaignFocus,
                'Most in one campaign, in MB (0 for no limit)',
              ),
              const SizedBox(height: 8),
              const Text(
                'Uploads are kept in the data folder, apart from the library. A limit saves when '
                'you press Return or leave its box.',
                style: TextStyle(fontSize: 12, color: GrimoireColors.textMuted),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Not saved - $_error',
                    key: const Key('uploads-error'),
                    style: const TextStyle(color: GrimoireColors.danger),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

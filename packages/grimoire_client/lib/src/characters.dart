/// Rules about characters that sit outside the sheet: where a character is
/// played, its status, and how an imported file is read. Mirrors the web's
/// `characterStatus.ts`, `useCharacterCampaigns.ts`, `importerLinks.ts` and the
/// choices `CharacterImportDialog.tsx` makes.
library;

import 'errors.dart';
import 'generated/models.g.dart';

/// Where a character stands in their story: the server's closed set
/// (`CHARACTER_STATUSES` in backend/routers/characters/_helpers.py).
const characterStatuses = ['active', 'retired', 'dead'];

/// The label a status is shown with; anything unknown reads as active, as the
/// server stores it.
String statusLabel(String? status) => switch (status) {
  'retired' => 'Retired',
  'dead' => 'Dead',
  _ => 'Active',
};

bool isActiveStatus(String? status) =>
    (status == null || status.isEmpty ? 'active' : status) == 'active';

/// The campaigns a character can be placed in: every one the user owns or has
/// joined. Invitations still waiting for an answer are left out, because the
/// server refuses a character in a game the player has not joined yet.
List<CampaignOut> placeableCampaigns(List<CampaignOut> campaigns) => [
  for (final c in campaigns)
    if (c.invitationStatus != 'invited') c,
];

/// The campaign choices for a character: [placeable], plus the character's own
/// campaign when the list leaves it out (an archived one is not listed by
/// default), so the current value always has an option to show.
List<({String id, String name})> campaignOptions(
  List<CampaignOut> placeable, {
  String? currentId,
  String? currentName,
}) => [
  for (final c in placeable) (id: c.id, name: c.name),
  if (currentId != null && currentId.isNotEmpty && !placeable.any((c) => c.id == currentId))
    (id: currentId, name: currentName == null || currentName.isEmpty ? '…' : currentName),
];

/// A link from an add-on's manifest as something safe to open: an absolute
/// http(s) URL, or null. A manifest is someone else's text, so `javascript:`
/// and friends never become links.
String? safeLink(Object? value) {
  final text = value is String ? value.trim() : '';
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
  return uri.scheme == 'http' || uri.scheme == 'https' ? text : null;
}

/// The import dialog's "Read it as" when the user has not chosen.
const importAuto = '';

/// "Read it as" Grimoire's own export, which `/characters/import` reads.
const importGrimoire = 'grimoire';

/// The most an imported file may weigh: the server's cap.
const maxImportBytes = 10 * 1024 * 1024;

/// A Grimoire character export names the sheet it was built on at its top.
bool isGrimoireExport(Object? payload) => payload is Map && payload['schema_id'] is String;

/// Whether a file goes to Grimoire's own import rather than an importer.
///
/// It does when the user chose Grimoire, when nothing else could read it (no
/// importers installed - [importers] null means the list is still loading),
/// or, on automatic, when the file is a Grimoire export.
bool readsAsGrimoire(String choice, List<ImporterSummary>? importers, Object? payload) =>
    choice == importGrimoire ||
    (choice == importAuto && importers != null && importers.isEmpty) ||
    (choice == importAuto && isGrimoireExport(payload));

/// Whether links can be imported: the chosen importer reads them, or - on
/// automatic - any installed one does.
bool acceptsLinks(String choice, List<ImporterSummary> importers) {
  final chosen = importers.where((i) => i.id == choice).firstOrNull;
  return chosen != null ? chosen.acceptsUrl : importers.any((i) => i.acceptsUrl);
}

/// The answers to send with an import read by [importerId]: only the inputs
/// it declares, trimmed, and only those filled in.
Map<String, String> importInputs(
  String importerId,
  List<ImporterSummary> importers,
  Map<String, String> answers,
) {
  final declared = importers.where((i) => i.id == importerId).firstOrNull?.inputs ?? const [];
  return {
    for (final input in declared)
      if ((answers[input.key] ?? '').trim().isNotEmpty) input.key: answers[input.key]!.trim(),
  };
}

/// When an import failed because the importer needs something typed first:
/// which importer, and the keys of the inputs it asked for. Null otherwise.
({String importerId, List<String> keys})? neededInputs(GrimoireException error) {
  final keys = error.detail?['needs_input'];
  if (keys is! List || keys.isEmpty) return null;
  final id = error.detail?['importer_id'];
  return (importerId: id is String ? id : '', keys: [for (final k in keys) '$k']);
}

/// The one-line summary under an installed importer: the files it reads,
/// whether it takes links, the sheet it builds on, and whether it is yours.
String importerSummary(ImporterSummary importer) => [
  (importer.extensions ?? const []).join(' '),
  if (importer.acceptsUrl) 'links',
  if (importer.sheetInstalled)
    'builds on ${importer.sheetName}'
  else
    'installs the ${importer.sheet} sheet on first use',
  if (importer.scope == 'user') 'installed for you',
].where((s) => s.isNotEmpty).join(' · ');

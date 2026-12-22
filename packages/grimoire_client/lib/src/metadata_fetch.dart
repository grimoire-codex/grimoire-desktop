import 'generated/models.g.dart';

// Fetching metadata and sending it to Grimoire Codex DB: how a field's value
// reads, which fields start ticked, and what a send carries. Mirrors the
// web's metadataFieldValue, MetadataFetchDialog and CodexSendForm.

/// How a field's value reads in a review: lists joined, links as label and
/// address, nothing as blank.
String formatValue(Object? value) {
  if (value == null || value == '') return '';
  if (value is List) {
    return [for (final e in value) _entry(e)].where((x) => x.isNotEmpty).join(', ');
  }
  return '$value';
}

String _entry(Object? e) {
  if (e == null) return '';
  if (e is! Map) return '$e';
  if (e['name'] case final n? when '$n'.isNotEmpty) return '$n';
  final label = '${e['label'] ?? ''}';
  final url = '${e['url'] ?? ''}';
  if (label.isNotEmpty && url.isNotEmpty) return '$label: $url';
  return url.isNotEmpty ? url : label;
}

/// What a fetched field's status says beside it.
String diffStatusLabel(String status) => switch (status) {
  'only_incoming' => 'New',
  'differs' => 'Differs',
  'same' => 'Already the same',
  'only_current' => 'Only here',
  _ => status,
};

/// The fields ticked to start with: only those the book or system has no
/// value for, so nothing it holds is overwritten without a choice.
Set<String> defaultFetchSelection(List<MetadataDiffField> fields) => {
  for (final f in fields)
    if (f.status == 'only_incoming') f.field,
};

/// What applying the ticked fields saves: their incoming values.
Map<String, Object?> fetchPayload(List<MetadataDiffField> fields, Set<String> ticked) => {
  for (final f in fields)
    if (ticked.contains(f.field)) f.field: f.incoming,
};

/// How a field is named in a review.
String fieldLabel(String field) =>
    const {
      'product_code': 'Product code',
      'publisher_url': 'Publisher link',
      'urls': 'Links',
      'character_builder_urls': 'Character builders',
      'dice_materials': 'Dice and materials',
      'system_family': 'System family',
      'parent_system': 'Parent system',
      'is_explicit': 'Explicit content',
      'is_system_agnostic': 'System agnostic',
      'is_one_page': 'One-page game',
      'page_count': 'Pages',
      'codex_id': 'Grimoire Codex DB record',
      'isbn': 'ISBN',
    }[field] ??
    (field.isEmpty ? field : field[0].toUpperCase() + field.substring(1).replaceAll('_', ' '));

// ------------------------------------------------------------ Grimoire Codex DB

/// The statuses a field is sent for: held here only, or held differently.
const codexSendable = {'only_local', 'differs'};

/// The fields whose text Grimoire Codex DB credits to where it came from.
const codexCreditable = ['description', 'tags'];

/// Choosing to send a new system along with a book.
const codexCreateSystem = 'create';

/// The fields that start ticked: the ones Grimoire Codex DB lacks or disagrees on.
Set<String> codexDefaultFields(CodexCompareResponse c) => {
  for (final f in c.fields)
    if (codexSendable.contains(f.status)) f.field,
};

/// The system a new book should join: an exact name match, or a new record
/// when nothing comes close; blank when the reader must choose.
String codexInitialSystem(CodexCompareResponse c) {
  final system = c.system;
  if (system == null || system.codexId != null) return '';
  final name = system.name.trim().toLowerCase();
  for (final x in system.candidates) {
    if (x.name.trim().toLowerCase() == name) return x.codexId;
  }
  return system.candidates.isEmpty ? codexCreateSystem : '';
}

/// Whether [url] can be given as where text came from: blank, or http(s).
bool codexSourceUrlOk(String url) =>
    url.trim().isEmpty || RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(url.trim());

/// What a send to Grimoire Codex DB carries, from the reader's choices.
/// Credit goes to [sourceName] for the creditable text being sent or already
/// held there unchanged; a new book's system goes along when it isn't linked.
Map<String, Object?> codexSubmitBody(
  CodexCompareResponse c, {
  required Set<String> fields,
  required bool cover,
  required String note,
  String sourceUrl = '',
  String? sourceName,
  bool credit = true,
  String system = '',
}) {
  final url = sourceUrl.trim();
  final creditFields = [
    for (final f in codexCreditable)
      if (fields.contains(f) || c.fields.any((r) => r.field == f && r.status == 'same')) f,
  ];
  final crediting =
      sourceName != null &&
      credit &&
      url.isNotEmpty &&
      codexSourceUrlOk(url) &&
      creditFields.isNotEmpty;
  final needsSystem = c.system != null && c.system!.codexId == null;
  return {
    'fields': fields.toList(),
    'note': note,
    'cover': cover,
    'sources': [if (url.isNotEmpty) url],
    if (crediting) 'attribution': {'source': sourceName, 'url': url, 'fields': creditFields},
    if (needsSystem)
      'system': system == codexCreateSystem ? {'create': true} : {'codex_id': system},
    'base_revision': ?c.revision,
  };
}

/// Whether a send has anything to carry: fields, or (to a linked record) a
/// cover or a credit alone; and a system when one is needed.
bool codexCanSend(
  CodexCompareResponse c, {
  required Set<String> fields,
  required bool cover,
  required bool crediting,
  required String sourceUrl,
  required String system,
}) {
  final needsSystem = c.system != null && c.system!.codexId == null;
  final payload = fields.isNotEmpty || (c.linked && (cover || crediting));
  return payload && codexSourceUrlOk(sourceUrl) && (!needsSystem || system.isNotEmpty);
}

/// What came of a send, in words.
String codexResultText(CodexSubmitResponse r) => switch (r.status) {
  'waiting_for_system' =>
    'The game system was sent and waits for review on Grimoire Codex DB. Send this book once '
        'it is approved.',
  'applied' => 'Sent and live on Grimoire Codex DB.',
  _ => 'Sent. It waits for review on Grimoire Codex DB.',
};

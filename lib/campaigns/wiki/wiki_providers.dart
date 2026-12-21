import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sources/client_providers.dart';
import '../campaign_providers.dart';

/// Which notes the tree lists: all, only the user's, and the hidden ones too.
typedef WikiListQuery = ({String campaignId, bool mine, bool hidden});

final wikiPagesProvider = FutureProvider.autoDispose.family<List<WikiPageListItem>, WikiListQuery>(
  (ref, q) => campaignClient(ref).wikiPages(q.campaignId, mine: q.mine, includeHidden: q.hidden),
);

typedef WikiPageKey = ({String campaignId, String pageId});

final wikiPageProvider = FutureProvider.autoDispose.family<WikiPageDetailOut, WikiPageKey>(
  (ref, k) => campaignClient(ref).wikiPage(k.campaignId, k.pageId),
);

/// Every note's title and headings, for suggesting `[[links]]`.
final wikiTitlesProvider = FutureProvider.autoDispose.family<List<WikiPageTitleOut>, String>(
  (ref, id) => campaignClient(ref).wikiTitles(id),
);

final wikiHistoryProvider = FutureProvider.autoDispose.family<WikiHistoryOut, WikiPageKey>(
  (ref, k) => campaignClient(ref).wikiHistory(k.campaignId, k.pageId),
);

final wikiRevisionProvider = FutureProvider.autoDispose
    .family<WikiRevisionOut, ({String campaignId, String pageId, String revisionId})>(
      (ref, k) => campaignClient(ref).wikiRevision(k.campaignId, k.pageId, k.revisionId),
    );

final wikiTrashProvider = FutureProvider.autoDispose.family<List<WikiTrashItemOut>, String>(
  (ref, id) => campaignClient(ref).wikiTrash(id),
);

/// A book's details, for naming a `[[book:…]]` embed.
final embeddedBookProvider = FutureProvider.autoDispose.family<BookDetail, String>(
  (ref, id) => campaignClient(ref).book(id),
);

/// After a change to campaign [campaignId]'s notes: its lists, the note open
/// now (whose backlinks and pins may follow from any change), the history of
/// note [pageId] if given, and the link suggestions.
void wikiChanged(WidgetRef ref, String campaignId, {String? pageId}) {
  ref.invalidate(wikiPagesProvider);
  ref.invalidate(wikiPageProvider);
  ref.invalidate(wikiTitlesProvider(campaignId));
  ref.invalidate(wikiTrashProvider(campaignId));
  ref.invalidate(noteDraftExistsProvider);
  if (pageId != null) {
    ref.invalidate(wikiHistoryProvider((campaignId: campaignId, pageId: pageId)));
  }
}

/// An edit to a note that hasn't been saved, kept on this computer so a
/// closed window doesn't lose it.
class NoteDraft {
  const NoteDraft({
    required this.fields,
    required this.pageType,
    required this.savedAt,
    this.updatedAt,
  });

  factory NoteDraft.fromJson(Map<String, Object?> json) => NoteDraft(
    fields: WikiPageFields.fromJson((json['fields'] as Map).cast<String, Object?>()),
    pageType: json['page_type'] as String? ?? 'note',
    savedAt: DateTime.tryParse(json['saved_at'] as String? ?? '') ?? DateTime.now(),
    updatedAt: json['updated_at'] as String?,
  );

  final WikiPageFields fields;
  final String pageType;
  final DateTime savedAt;

  /// The note's `updated_at` when the edit began: a newer one means the note
  /// has been saved since, and restoring replaces that.
  final String? updatedAt;

  Map<String, Object?> toJson() => {
    'fields': fields.toJson(),
    'page_type': pageType,
    'saved_at': savedAt.toIso8601String(),
    'updated_at': updatedAt,
  };
}

/// Where drafts are kept.
abstract class NoteDraftStore {
  Future<NoteDraft?> read(String key);
  Future<void> write(String key, NoteDraft draft);
  Future<void> remove(String key);
}

class PrefsNoteDraftStore implements NoteDraftStore {
  PrefsNoteDraftStore([SharedPreferencesAsync? prefs]) : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<NoteDraft?> read(String key) async {
    final raw = await _prefs.getString(key);
    if (raw == null) return null;
    try {
      return NoteDraft.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } on Object {
      await _prefs.remove(key);
      return null;
    }
  }

  @override
  Future<void> write(String key, NoteDraft draft) =>
      _prefs.setString(key, jsonEncode(draft.toJson()));

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

final noteDraftStoreProvider = Provider<NoteDraftStore>((ref) => PrefsNoteDraftStore());

/// The key a draft of [pageId] (null for a new note) is kept under: per
/// server, user and campaign, so one person's draft never reaches another.
String noteDraftKey(WidgetRef ref, String? userId, String campaignId, String? pageId) {
  final source = ref.read(activeSourceProvider)?.id ?? '';
  return 'grimoire_note_draft:$source:${userId ?? ''}:$campaignId:${pageId ?? 'new'}';
}

/// Whether the note has an unsaved draft on this computer.
final noteDraftExistsProvider = FutureProvider.autoDispose.family<bool, String>(
  (ref, key) async => await ref.watch(noteDraftStoreProvider).read(key) != null,
);

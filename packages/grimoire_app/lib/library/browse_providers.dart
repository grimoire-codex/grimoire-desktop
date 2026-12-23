import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';
import '../sources/source.dart';
import '../widgets/async_body.dart';

// What a person keeps on the server about browsing: saved filters, pins and
// favorites. A folder on this Mac has none of them, so each reads as empty
// there and its controls stay hidden.

/// Whether the open library is a server's, with saved filters, pins and favorites.
final onServerProvider = Provider<bool>(
  (ref) => ref.watch(activeSourceProvider)?.kind == SourceKind.remote,
);

GrimoireClient? _client(Ref ref) =>
    ref.watch(onServerProvider) ? ref.watch(activeClientProvider) : null;

/// Your saved filters for one list, with the one applied on arrival.
class SavedFilters extends AsyncNotifier<List<SavedFilterOut>> {
  SavedFilters(this.scope);

  final String scope;

  @override
  Future<List<SavedFilterOut>> build() async {
    final client = _client(ref);
    if (client == null) return const [];
    return client.savedFilters(scope);
  }

  GrimoireClient get _c => ref.read(activeClientProvider)!;

  /// Saves the [state] as [name]; a readable error, or null once saved.
  Future<String?> save(String name, SortFilterState state, {bool asDefault = false}) async {
    try {
      await _c.saveFilter(scope, name.trim(), state.toJson(), asDefault: asDefault);
      ref.invalidateSelf();
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }

  Future<String?> setDefault(String id, bool isDefault) async {
    try {
      await _c.setDefaultFilter(id, isDefault);
      ref.invalidateSelf();
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }

  Future<String?> remove(String id) async {
    try {
      await _c.deleteFilter(id);
      state = AsyncData([...?state.value?.where((f) => f.id != id)]);
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }
}

final savedFiltersProvider = AsyncNotifierProvider.autoDispose
    .family<SavedFilters, List<SavedFilterOut>, String>(SavedFilters.new);

/// Your pins in one view, oldest first. A toggle shows at once and is taken
/// back if the server refuses, so a pin never claims to be saved when it isn't.
class Pins extends AsyncNotifier<List<PinOut>> {
  Pins(this.collection);

  final String collection;

  @override
  Future<List<PinOut>> build() async {
    final client = _client(ref);
    if (client == null) return const [];
    return client.pins(collection);
  }

  List<PinOut> get _pins => state.value ?? const [];

  bool isPinned(String target) => _pins.any((p) => p.target == target);

  /// Pins [target], or unpins it; a readable error, or null.
  Future<String?> toggle(String target) async {
    final client = ref.read(onServerProvider) ? ref.read(activeClientProvider) : null;
    if (client == null) return null;
    final existing = _pins.where((p) => p.target == target).firstOrNull;
    if (existing != null) {
      state = AsyncData([..._pins.where((p) => p.id != existing.id)]);
      try {
        await client.removePin(existing.id);
        return null;
      } on GrimoireException catch (e) {
        if (ref.mounted) state = AsyncData([..._pins, existing]);
        return describeError(e);
      }
    }
    try {
      final pin = await client.addPin(collection, target);
      if (ref.mounted) state = AsyncData([..._pins.where((p) => p.id != pin.id), pin]);
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }
}

final pinsProvider = AsyncNotifierProvider.autoDispose.family<Pins, List<PinOut>, String>(Pins.new);

/// What you have favorited, as `type:id` keys.
class Favorites extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final client = _client(ref);
    if (client == null) return const {};
    return {for (final f in await client.favorites()) '${f.itemType}:${f.itemId}'};
  }

  bool has(String type, String id) => state.value?.contains('$type:$id') ?? false;

  /// Favorites [type] [id], or no longer; shown at once and taken back if the
  /// server refuses. A readable error, or null.
  Future<String?> toggle(String type, String id) async {
    final client = ref.read(onServerProvider) ? ref.read(activeClientProvider) : null;
    if (client == null) return null;
    final key = '$type:$id';
    final before = state.value ?? const <String>{};
    final adding = !before.contains(key);
    state = AsyncData(adding ? {...before, key} : ({...before}..remove(key)));
    try {
      adding ? await client.addFavorite(type, id) : await client.removeFavorite(type, id);
      return null;
    } on GrimoireException catch (e) {
      if (ref.mounted) {
        final now = state.value ?? const <String>{};
        state = AsyncData(adding ? ({...now}..remove(key)) : {...now, key});
      }
      return describeError(e);
    }
  }
}

final favoritesProvider = AsyncNotifierProvider<Favorites, Set<String>>(Favorites.new);

/// Each list's sort and filters for the rest of the session, so coming back to
/// it keeps them. Null until first set: the list's default filter applies then.
class ListSortFilter extends Notifier<Map<String, SortFilterState>> {
  @override
  Map<String, SortFilterState> build() {
    // Another library starts afresh.
    ref.watch(activeSourceIdProvider);
    return const {};
  }

  void set(String list, SortFilterState value) => state = {...state, list: value};

  /// Sets [list] unless something already has.
  void setIfUnset(String list, SortFilterState value) {
    if (ref.mounted && !state.containsKey(list)) set(list, value);
  }
}

/// The sort and filters [list] opens with on this visit: what it was left at,
/// or else the default saved filter of [scope] once the saved filters are
/// known (and [start] until then, or when there is none).
SortFilterState openingState(
  WidgetRef ref,
  String list,
  String scope, {
  SortFilterState start = const SortFilterState(),
}) {
  final stored = ref.watch(listSortFilterProvider)[list];
  if (stored != null) return stored;
  final saved = ref.watch(savedFiltersProvider(scope));
  if (ref.watch(onServerProvider) && saved.isLoading) return start;
  final preset = saved.value?.where((f) => f.isDefault).firstOrNull;
  final opening = preset == null ? start : SortFilterState.fromJson(preset.state);
  final lists = ref.read(listSortFilterProvider.notifier);
  Future.microtask(() => lists.setIfUnset(list, opening));
  return opening;
}

final listSortFilterProvider = NotifierProvider<ListSortFilter, Map<String, SortFilterState>>(
  ListSortFilter.new,
);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../sources/client_providers.dart';
import '../widgets/async_body.dart';

GrimoireClient _client(Ref ref) => ref.read(activeClientProvider)!;

/// Every permanent account, kept in step with the admin's changes so a row
/// updates in place rather than the whole list reloading.
class UsersController extends AsyncNotifier<List<UserOut>> {
  @override
  Future<List<UserOut>> build() => ref.watch(activeClientProvider)!.users();

  List<UserOut> get _users => state.value ?? const [];

  /// Saves [changes] to account [id]; a readable error, or null once saved.
  Future<String?> change(String id, UserUpdate changes) async {
    try {
      final answer = await _client(ref).updateUser(id, changes);
      state = AsyncData([for (final u in _users) u.id == id ? withUpdate(u, answer) : u]);
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }

  /// Adds [user] (made here, or a converted guest) in its place by name. A
  /// list not loaded yet is read again instead, so it can't lose the rest.
  void added(UserOut user) {
    if (!state.hasValue) return ref.invalidateSelf();
    state = AsyncData(
      [..._users.where((u) => u.id != user.id), user]
        ..sort((a, b) => a.username.toLowerCase().compareTo(b.username.toLowerCase())),
    );
  }

  /// Deletes account [id]; a readable error, or null once it is gone.
  Future<String?> delete(String id) async {
    try {
      await _client(ref).deleteUser(id);
      state = AsyncData([..._users.where((u) => u.id != id)]);
      return null;
    } on GrimoireException catch (e) {
      return describeError(e);
    }
  }
}

final usersProvider = AsyncNotifierProvider.autoDispose<UsersController, List<UserOut>>(
  UsersController.new,
);

/// The guests GMs invited, less the ones converted, merged or deleted here.
class GuestAccountsController extends AsyncNotifier<List<GuestAccountOut>> {
  @override
  Future<List<GuestAccountOut>> build() => ref.watch(activeClientProvider)!.guestAccounts();

  void removed(Iterable<String> ids) {
    final gone = ids.toSet();
    state = AsyncData([...?state.value?.where((g) => !gone.contains(g.id))]);
  }
}

final guestAccountsProvider =
    AsyncNotifierProvider.autoDispose<GuestAccountsController, List<GuestAccountOut>>(
      GuestAccountsController.new,
    );

/// Whether this server signs people in with passwords, and how long one must be.
final passwordRulesProvider = FutureProvider.autoDispose<({bool enabled, int minLength})>((
  ref,
) async {
  final client = ref.watch(activeClientProvider)!;
  final config = await client.authConfig();
  final status = await client.authStatus();
  return (enabled: config.passwordAuthEnabled, minLength: status.passwordMinLength);
});

final accessGrantsProvider = FutureProvider.autoDispose.family<List<AccessGrantOut>, String>(
  (ref, userId) => ref.watch(activeClientProvider)!.accessGrants(userId),
);

/// The admin-only systems, children included, by name: the ones a GM can be
/// granted.
final restrictedSystemsProvider = FutureProvider.autoDispose<List<SystemSummary>>((ref) async {
  final systems = await ref.watch(activeClientProvider)!.systems(includeChildren: true);
  return [
    for (final s in systems)
      if (grantable(s.accessLevel)) s,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

/// The admin-only books, by title.
final restrictedBooksProvider = FutureProvider.autoDispose<List<BookListItem>>((ref) async {
  final books = [
    for (final b in await ref.watch(activeClientProvider)!.restrictedBooks())
      if (grantable(b.effectiveAccessLevel)) b,
  ];
  return books..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
});

final userCampaignsProvider = FutureProvider.autoDispose.family<List<AdminCampaignOut>, String>(
  (ref, userId) => ref.watch(activeClientProvider)!.userCampaigns(userId),
);

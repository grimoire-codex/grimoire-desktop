import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/library_repository.dart';
import '../sources/source.dart';

/// What the app built on this package says about itself. The screens are the
/// same everywhere; this is the short list of things that aren't.
class AppHost {
  const AppHost({
    required this.userAgent,
    required this.device,
    this.phone = false,
    this.localLibraries,
  });

  /// Sent as User-Agent, so the server's list of sign-ins names the app.
  final String userAgent;

  /// What messages call the machine it runs on: "computer", "phone".
  final String device;

  /// A touch app with tabs along the foot, rather than a window with a sidebar.
  final bool phone;

  /// Libraries in folders on this machine. Null where the app only opens
  /// servers, and every way in to a local library is then left out.
  final LocalLibraries? localLibraries;
}

/// Set in each app's `main()`.
final appHostProvider = Provider<AppHost>(
  (ref) => throw UnimplementedError('appHostProvider is set in main()'),
);

/// The app's own folder in Application Support. Set in `main` (tests use a temp folder).
final appDataDirProvider = Provider<String>(
  (ref) => throw UnimplementedError('appDataDirProvider is set in main()'),
);

/// Libraries kept in folders on this machine, catalogued by the app itself.
abstract interface class LocalLibraries {
  /// The library behind a [SourceKind.local] source, opened on first use.
  RevisedLibrary open(Ref ref, String sourceId);

  /// What the open library's indexing is doing, for the foot of the sidebar.
  Widget status();

  /// Asks for a folder and opens it as a library.
  Future<void> add(BuildContext context, WidgetRef ref);

  /// Where [source] is, for display.
  String describe(Source source);

  /// Closes a library that has been taken off the list and deletes its catalog.
  Future<void> discard(WidgetRef ref, String sourceId);
}

/// A library whose contents change under the screens showing it.
abstract interface class RevisedLibrary implements LibraryRepository {
  /// Ticks when what the screens show may have changed.
  ValueListenable<int> get revision;
}

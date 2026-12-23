import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The pages opened one after another, oldest first.
///
/// Screens move with `context.go`, which replaces the page, as suits a window
/// with a sidebar. A phone's Back button expects to retrace those steps, so
/// they are kept here. A plain list rather than watched state: the router adds
/// to it while the page is being built, and only Back reads it.
class PageHistory {
  final pages = <String>[];

  static const _longest = 50;

  /// Notes [location] opened. Going to a page already in the trail (a tab, or
  /// Back itself) returns to it, instead of adding a loop to walk back through.
  void opened(String location) {
    final at = pages.lastIndexOf(location);
    if (at >= 0) {
      pages.length = at + 1;
      return;
    }
    pages.add(location);
    if (pages.length > _longest) pages.removeAt(0);
  }

  /// The page to go back to from [location], or null at the start.
  String? before(String location) {
    final at = pages.lastIndexOf(location);
    if (at < 0) return pages.lastOrNull;
    return at == 0 ? null : pages[at - 1];
  }

  /// Forgets the trail, when another library is opened.
  void clear() => pages.clear();
}

final pageHistoryProvider = Provider<PageHistory>((ref) => PageHistory());

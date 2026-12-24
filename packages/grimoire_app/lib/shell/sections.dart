import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../campaigns/campaign_providers.dart';
import '../sources/client_providers.dart';
import '../sources/source.dart';

/// One place the app's navigation leads to.
class AppSection {
  const AppSection(this.path, this.label, this.icon, {this.also = const []});

  final String path;
  final String label;
  final IconData icon;

  /// Other paths that belong to it, so it stays marked while they are open.
  final List<String> also;

  bool holds(String location) =>
      location == path || location.startsWith('$path/') || also.any((p) => location.startsWith(p));
}

const librarySection = AppSection(
  '/library',
  'Library',
  Icons.auto_stories_outlined,
  also: ['/system/'],
);
const armorySection = AppSection('/armory', 'Armory', Icons.shield_outlined);
const mapsSection = AppSection('/maps', 'Maps', Icons.map_outlined);
const audioSection = AppSection('/audio', 'Audio', Icons.music_note_outlined);
const tokensSection = AppSection('/tokens', 'Tokens', Icons.person_pin_circle_outlined);
const campaignsSection = AppSection('/campaigns', 'Campaigns', Icons.history_edu);
const charactersSection = AppSection('/characters', 'Characters', Icons.person_outline);
const favoritesSection = AppSection('/favorites', 'Favorites', Icons.favorite_border);
const tagsSection = AppSection('/tags', 'Tags', Icons.sell_outlined);
const downloadsSection = AppSection('/downloads', 'Downloads', Icons.offline_pin_outlined);
const searchSection = AppSection('/search', 'Search', Icons.search);
const settingsSection = AppSection(
  '/settings',
  'Settings',
  Icons.settings_outlined,
  also: ['/duplicates'],
);

/// The sections the open library offers, in the sidebar's order: a server's
/// admin can hide some, a campaign's guest has only campaigns and characters,
/// and a local library holds only books. Settings is listed apart, as the
/// navigation sets it apart.
final sectionsProvider = Provider.autoDispose<List<AppSection>>((ref) {
  final source = ref.watch(activeSourceProvider);
  if (source == null) return const [librarySection, armorySection, searchSection];
  if (source.kind == SourceKind.local) {
    return const [librarySection, armorySection, searchSection];
  }
  // Hiding Campaigns hides Characters too, as on the web.
  if (source.guest) return const [campaignsSection, charactersSection];
  final hidden = ref.watch(uiSettingsProvider).value ?? const UISettingsResponse();
  return [
    if (!hidden.hideLibrary) librarySection,
    if (!hidden.hideArmory) armorySection,
    if (!hidden.hideMaps) mapsSection,
    if (!hidden.hideAudio) audioSection,
    if (!hidden.hideTokens) tokensSection,
    if (!hidden.hideCampaigns) ...[campaignsSection, charactersSection],
    favoritesSection,
    tagsSection,
    downloadsSection,
    searchSection,
  ];
});

/// Whether the open library has a Settings page: a server's, for its users.
final hasSettingsProvider = Provider.autoDispose<bool>((ref) {
  final source = ref.watch(activeSourceProvider);
  return source != null && source.kind == SourceKind.remote && !source.guest;
});

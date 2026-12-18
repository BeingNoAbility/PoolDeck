import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/theme/palette_tokens.dart';

/// Pure-local visual identity & ARB-backed taxonomy for TrueNAS Official Catalog
/// and subscribed community store categories.
class CatalogCategoryVisual {
  const CatalogCategoryVisual({
    required this.icon,
    required this.color,
    this.labelKey,
    this.rawFallback,
  });

  final IconData icon;
  final Color color;
  final String? labelKey;
  final String? rawFallback;

  String label(AppLocalizations l10n) {
    if (labelKey == null) return rawFallback ?? l10n.catLabelFallback;
    return switch (labelKey!) {
      'media' => l10n.catLabelMedia,
      'photos' => l10n.catLabelPhotos,
      'photography' => l10n.catLabelPhotography,
      'storage' => l10n.catLabelStorage,
      'backup' => l10n.mobBackup,
      'downloads' => l10n.catLabelDownloads,
      'networking' => l10n.catLabelNetworking,
      'network' => l10n.catLabelNetwork,
      'security' => l10n.catLabelSecurity,
      'authentication' => l10n.catLabelAuth,
      'home-automation' => l10n.catLabelHomeAuto,
      'home' => l10n.catLabelHome,
      'productivity' => l10n.catLabelProductivity,
      'ai' => l10n.catLabelAi,
      'databases' => l10n.catLabelDatabases,
      'database' => l10n.catLabelDatabase,
      'monitoring' => l10n.catLabelMonitoring,
      'cameras' => l10n.catLabelCameras,
      'financial' => l10n.catLabelFinancial,
      'finance' => l10n.catLabelFinance,
      'developer' => l10n.catLabelDeveloper,
      'development' => l10n.catLabelDevelopment,
      'games' => l10n.catLabelGames,
      'gaming' => l10n.catLabelGaming,
      'books' => l10n.catLabelBooks,
      'music' => l10n.catLabelMusic,
      'communication' => l10n.catLabelCommunication,
      'tools' => l10n.catLabelTools,
      'utilities' => l10n.catLabelUtilities,
      'web' => l10n.catLabelWeb,
      'cloud' => l10n.catLabelCloud,
      'analytics' => l10n.catLabelAnalytics,
      'education' => l10n.catLabelEducation,
      'custom' => l10n.catLabelCustom,
      'fitness' => l10n.catLabelFitness,
      'health' => l10n.catLabelHealth,
      'management' => l10n.catLabelManagement,
      'social' => l10n.catLabelSocial,
      'others' => l10n.catLabelOthers,
      _ => l10n.catLabelFallback,
    };
  }
}

class CatalogCategoryPresenter {
  const CatalogCategoryPresenter._();

  static const Map<String, CatalogCategoryVisual> _catalog = {
    'media': CatalogCategoryVisual(labelKey: 'media', icon: Icons.movie_creation_rounded, color: CatalogCategoryPalette.sky),
    'photos': CatalogCategoryVisual(labelKey: 'photos', icon: Icons.photo_library_rounded, color: CatalogCategoryPalette.pink),
    'photography': CatalogCategoryVisual(labelKey: 'photography', icon: Icons.photo_library_rounded, color: CatalogCategoryPalette.pink),
    'storage': CatalogCategoryVisual(labelKey: 'storage', icon: Icons.folder_shared_rounded, color: CatalogCategoryPalette.teal),
    'backup': CatalogCategoryVisual(labelKey: 'backup', icon: Icons.cloud_sync_rounded, color: CatalogCategoryPalette.emerald),
    'download': CatalogCategoryVisual(labelKey: 'downloads', icon: Icons.downloading_rounded, color: CatalogCategoryPalette.blue),
    'downloads': CatalogCategoryVisual(labelKey: 'downloads', icon: Icons.downloading_rounded, color: CatalogCategoryPalette.blue),
    'downloader': CatalogCategoryVisual(labelKey: 'downloads', icon: Icons.downloading_rounded, color: CatalogCategoryPalette.blue),
    'networking': CatalogCategoryVisual(labelKey: 'networking', icon: Icons.hub_rounded, color: CatalogCategoryPalette.indigo),
    'network': CatalogCategoryVisual(labelKey: 'network', icon: Icons.hub_rounded, color: CatalogCategoryPalette.indigo),
    'security': CatalogCategoryVisual(labelKey: 'security', icon: Icons.shield_rounded, color: CatalogCategoryPalette.violet),
    'authentication': CatalogCategoryVisual(labelKey: 'authentication', icon: Icons.verified_user_rounded, color: CatalogCategoryPalette.violet),
    'home-automation': CatalogCategoryVisual(labelKey: 'home-automation', icon: Icons.home_max_rounded, color: CatalogCategoryPalette.amber),
    'home': CatalogCategoryVisual(labelKey: 'home', icon: Icons.home_rounded, color: CatalogCategoryPalette.amber),
    'productivity': CatalogCategoryVisual(labelKey: 'productivity', icon: Icons.edit_note_rounded, color: CatalogCategoryPalette.cyan),
    'ai': CatalogCategoryVisual(labelKey: 'ai', icon: Icons.auto_awesome_rounded, color: CatalogCategoryPalette.purple),
    'databases': CatalogCategoryVisual(labelKey: 'databases', icon: Icons.storage_rounded, color: CatalogCategoryPalette.slate),
    'database': CatalogCategoryVisual(labelKey: 'database', icon: Icons.storage_rounded, color: CatalogCategoryPalette.slate),
    'monitoring': CatalogCategoryVisual(labelKey: 'monitoring', icon: Icons.monitor_heart_rounded, color: CatalogCategoryPalette.green),
    'cameras': CatalogCategoryVisual(labelKey: 'cameras', icon: Icons.videocam_rounded, color: CatalogCategoryPalette.red),
    'financial': CatalogCategoryVisual(labelKey: 'financial', icon: Icons.account_balance_wallet_rounded, color: CatalogCategoryPalette.emerald),
    'finance': CatalogCategoryVisual(labelKey: 'finance', icon: Icons.account_balance_wallet_rounded, color: CatalogCategoryPalette.emerald),
    'developer': CatalogCategoryVisual(labelKey: 'developer', icon: Icons.code_rounded, color: CatalogCategoryPalette.azure),
    'development': CatalogCategoryVisual(labelKey: 'development', icon: Icons.code_rounded, color: CatalogCategoryPalette.azure),
    'games': CatalogCategoryVisual(labelKey: 'games', icon: Icons.sports_esports_rounded, color: CatalogCategoryPalette.orange),
    'gaming': CatalogCategoryVisual(labelKey: 'gaming', icon: Icons.sports_esports_rounded, color: CatalogCategoryPalette.orange),
    'books': CatalogCategoryVisual(labelKey: 'books', icon: Icons.menu_book_rounded, color: CatalogCategoryPalette.ochre),
    'music': CatalogCategoryVisual(labelKey: 'music', icon: Icons.music_note_rounded, color: CatalogCategoryPalette.pink),
    'communication': CatalogCategoryVisual(labelKey: 'communication', icon: Icons.forum_rounded, color: CatalogCategoryPalette.blue),
    'tools': CatalogCategoryVisual(labelKey: 'tools', icon: Icons.build_rounded, color: CatalogCategoryPalette.charcoal),
    'utilities': CatalogCategoryVisual(labelKey: 'utilities', icon: Icons.widgets_rounded, color: CatalogCategoryPalette.charcoal),
    'web': CatalogCategoryVisual(labelKey: 'web', icon: Icons.language_rounded, color: CatalogCategoryPalette.sky),
    'cloud': CatalogCategoryVisual(labelKey: 'cloud', icon: Icons.cloud_rounded, color: CatalogCategoryPalette.azure),
    'analytics': CatalogCategoryVisual(labelKey: 'analytics', icon: Icons.analytics_rounded, color: CatalogCategoryPalette.indigo),
    'education': CatalogCategoryVisual(labelKey: 'education', icon: Icons.school_rounded, color: CatalogCategoryPalette.deepTeal),
    'custom': CatalogCategoryVisual(labelKey: 'custom', icon: Icons.tune_rounded, color: CatalogCategoryPalette.indigo),
    'fitness': CatalogCategoryVisual(labelKey: 'fitness', icon: Icons.fitness_center_rounded, color: CatalogCategoryPalette.emerald),
    'health': CatalogCategoryVisual(labelKey: 'health', icon: Icons.favorite_rounded, color: CatalogCategoryPalette.rose),
    'management': CatalogCategoryVisual(labelKey: 'management', icon: Icons.admin_panel_settings_rounded, color: CatalogCategoryPalette.azure),
    'social': CatalogCategoryVisual(labelKey: 'social', icon: Icons.groups_rounded, color: CatalogCategoryPalette.pink),
    'others': CatalogCategoryVisual(labelKey: 'others', icon: Icons.more_horiz_rounded, color: CatalogCategoryPalette.slate),
    'other': CatalogCategoryVisual(labelKey: 'others', icon: Icons.more_horiz_rounded, color: CatalogCategoryPalette.slate),
  };

  static const CatalogCategoryVisual _fallback = CatalogCategoryVisual(
    labelKey: 'fallback',
    icon: Icons.apps_rounded,
    color: CatalogCategoryPalette.azure,
  );

  static CatalogCategoryVisual resolve(String rawCategory) {
    final key = rawCategory.trim().toLowerCase().replaceAll('_', '-');
    if (key.isEmpty) return _fallback;
    final exact = _catalog[key];
    if (exact != null) return exact;
    for (final entry in _catalog.entries) {
      if (key.contains(entry.key) || entry.key.contains(key)) {
        return entry.value;
      }
    }
    return CatalogCategoryVisual(
      rawFallback: rawCategory.trim(),
      icon: _fallback.icon,
      color: _fallback.color,
    );
  }

  static String localizedLabel(String rawCategory, AppLocalizations l10n) {
    final key = rawCategory.trim().toLowerCase().replaceAll('_', '-');
    final exact = _catalog[key];
    if (exact != null) return exact.label(l10n);
    for (final entry in _catalog.entries) {
      if (key.contains(entry.key)) {
        return entry.value.label(l10n);
      }
    }
    if (rawCategory.trim().isEmpty) return _fallback.label(l10n);
    final raw = rawCategory.trim();
    return raw[0].toUpperCase() + raw.substring(1);
  }
}

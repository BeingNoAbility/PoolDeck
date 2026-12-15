import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';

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
      'backup' => l10n.catLabelBackup,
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
    'media': CatalogCategoryVisual(labelKey: 'media', icon: Icons.movie_creation_rounded, color: Color(0xFF0EA5E9)),
    'photos': CatalogCategoryVisual(labelKey: 'photos', icon: Icons.photo_library_rounded, color: Color(0xFFEC4899)),
    'photography': CatalogCategoryVisual(labelKey: 'photography', icon: Icons.photo_library_rounded, color: Color(0xFFEC4899)),
    'storage': CatalogCategoryVisual(labelKey: 'storage', icon: Icons.folder_shared_rounded, color: Color(0xFF14B8A6)),
    'backup': CatalogCategoryVisual(labelKey: 'backup', icon: Icons.cloud_sync_rounded, color: Color(0xFF10B981)),
    'download': CatalogCategoryVisual(labelKey: 'downloads', icon: Icons.downloading_rounded, color: Color(0xFF3B82F6)),
    'downloads': CatalogCategoryVisual(labelKey: 'downloads', icon: Icons.downloading_rounded, color: Color(0xFF3B82F6)),
    'downloader': CatalogCategoryVisual(labelKey: 'downloads', icon: Icons.downloading_rounded, color: Color(0xFF3B82F6)),
    'networking': CatalogCategoryVisual(labelKey: 'networking', icon: Icons.hub_rounded, color: Color(0xFF6366F1)),
    'network': CatalogCategoryVisual(labelKey: 'network', icon: Icons.hub_rounded, color: Color(0xFF6366F1)),
    'security': CatalogCategoryVisual(labelKey: 'security', icon: Icons.shield_rounded, color: Color(0xFF8B5CF6)),
    'authentication': CatalogCategoryVisual(labelKey: 'authentication', icon: Icons.verified_user_rounded, color: Color(0xFF8B5CF6)),
    'home-automation': CatalogCategoryVisual(labelKey: 'home-automation', icon: Icons.home_max_rounded, color: Color(0xFFF59E0B)),
    'home': CatalogCategoryVisual(labelKey: 'home', icon: Icons.home_rounded, color: Color(0xFFF59E0B)),
    'productivity': CatalogCategoryVisual(labelKey: 'productivity', icon: Icons.edit_note_rounded, color: Color(0xFF06B6D4)),
    'ai': CatalogCategoryVisual(labelKey: 'ai', icon: Icons.auto_awesome_rounded, color: Color(0xFFA855F7)),
    'databases': CatalogCategoryVisual(labelKey: 'databases', icon: Icons.storage_rounded, color: Color(0xFF64748B)),
    'database': CatalogCategoryVisual(labelKey: 'database', icon: Icons.storage_rounded, color: Color(0xFF64748B)),
    'monitoring': CatalogCategoryVisual(labelKey: 'monitoring', icon: Icons.monitor_heart_rounded, color: Color(0xFF22C55E)),
    'cameras': CatalogCategoryVisual(labelKey: 'cameras', icon: Icons.videocam_rounded, color: Color(0xFFEF4444)),
    'financial': CatalogCategoryVisual(labelKey: 'financial', icon: Icons.account_balance_wallet_rounded, color: Color(0xFF10B981)),
    'finance': CatalogCategoryVisual(labelKey: 'finance', icon: Icons.account_balance_wallet_rounded, color: Color(0xFF10B981)),
    'developer': CatalogCategoryVisual(labelKey: 'developer', icon: Icons.code_rounded, color: Color(0xFF0284C7)),
    'development': CatalogCategoryVisual(labelKey: 'development', icon: Icons.code_rounded, color: Color(0xFF0284C7)),
    'games': CatalogCategoryVisual(labelKey: 'games', icon: Icons.sports_esports_rounded, color: Color(0xFFF97316)),
    'gaming': CatalogCategoryVisual(labelKey: 'gaming', icon: Icons.sports_esports_rounded, color: Color(0xFFF97316)),
    'books': CatalogCategoryVisual(labelKey: 'books', icon: Icons.menu_book_rounded, color: Color(0xFFD97706)),
    'music': CatalogCategoryVisual(labelKey: 'music', icon: Icons.music_note_rounded, color: Color(0xFFEC4899)),
    'communication': CatalogCategoryVisual(labelKey: 'communication', icon: Icons.forum_rounded, color: Color(0xFF3B82F6)),
    'tools': CatalogCategoryVisual(labelKey: 'tools', icon: Icons.build_rounded, color: Color(0xFF475569)),
    'utilities': CatalogCategoryVisual(labelKey: 'utilities', icon: Icons.widgets_rounded, color: Color(0xFF475569)),
    'web': CatalogCategoryVisual(labelKey: 'web', icon: Icons.language_rounded, color: Color(0xFF0EA5E9)),
    'cloud': CatalogCategoryVisual(labelKey: 'cloud', icon: Icons.cloud_rounded, color: Color(0xFF0284C7)),
    'analytics': CatalogCategoryVisual(labelKey: 'analytics', icon: Icons.analytics_rounded, color: Color(0xFF6366F1)),
    'education': CatalogCategoryVisual(labelKey: 'education', icon: Icons.school_rounded, color: Color(0xFF0D9488)),
    'custom': CatalogCategoryVisual(labelKey: 'custom', icon: Icons.tune_rounded, color: Color(0xFF6366F1)),
    'fitness': CatalogCategoryVisual(labelKey: 'fitness', icon: Icons.fitness_center_rounded, color: Color(0xFF10B981)),
    'health': CatalogCategoryVisual(labelKey: 'health', icon: Icons.favorite_rounded, color: Color(0xFFF43F5E)),
    'management': CatalogCategoryVisual(labelKey: 'management', icon: Icons.admin_panel_settings_rounded, color: Color(0xFF0284C7)),
    'social': CatalogCategoryVisual(labelKey: 'social', icon: Icons.groups_rounded, color: Color(0xFFEC4899)),
    'others': CatalogCategoryVisual(labelKey: 'others', icon: Icons.more_horiz_rounded, color: Color(0xFF64748B)),
    'other': CatalogCategoryVisual(labelKey: 'others', icon: Icons.more_horiz_rounded, color: Color(0xFF64748B)),
  };

  static const CatalogCategoryVisual _fallback = CatalogCategoryVisual(
    labelKey: 'fallback',
    icon: Icons.apps_rounded,
    color: Color(0xFF0284C7),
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

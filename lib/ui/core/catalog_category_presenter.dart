import 'package:material_ui/material_ui.dart';

/// Pure-local visual identity & bilingual taxonomy for TrueNAS Official Catalog
/// and subscribed community store categories.
///
/// Architectural guarantee:
/// - Zero silent third-party CDN image fetches (preserves PoolDeck's 100% local
///   offline privacy promise and prevents 570 SVG/PNG network & RAM bloat).
/// - Replaces the wall of identical green shields with distinct, scannable
///   category-colored squircle badges and clean Chinese/English category names.
class CatalogCategoryVisual {
  const CatalogCategoryVisual({
    required this.zhLabel,
    required this.enLabel,
    required this.icon,
    required this.color,
  });

  final String zhLabel;
  final String enLabel;
  final IconData icon;
  final Color color;

  String label({required bool isZh}) => isZh ? zhLabel : enLabel;
}

class CatalogCategoryPresenter {
  const CatalogCategoryPresenter._();

  static const Map<String, CatalogCategoryVisual> _catalog = {
    'media': CatalogCategoryVisual(
      zhLabel: '影音娱乐',
      enLabel: 'Media',
      icon: Icons.movie_creation_rounded,
      color: Color(0xFF0EA5E9),
    ),
    'photos': CatalogCategoryVisual(
      zhLabel: '相册影像',
      enLabel: 'Photos',
      icon: Icons.photo_library_rounded,
      color: Color(0xFFEC4899),
    ),
    'photography': CatalogCategoryVisual(
      zhLabel: '相册影像',
      enLabel: 'Photography',
      icon: Icons.photo_library_rounded,
      color: Color(0xFFEC4899),
    ),
    'storage': CatalogCategoryVisual(
      zhLabel: '文件与存储',
      enLabel: 'Storage',
      icon: Icons.folder_shared_rounded,
      color: Color(0xFF14B8A6),
    ),
    'backup': CatalogCategoryVisual(
      zhLabel: '备份同步',
      enLabel: 'Backup',
      icon: Icons.cloud_sync_rounded,
      color: Color(0xFF10B981),
    ),
    'download': CatalogCategoryVisual(
      zhLabel: '下载工具',
      enLabel: 'Downloads',
      icon: Icons.downloading_rounded,
      color: Color(0xFF3B82F6),
    ),
    'downloads': CatalogCategoryVisual(
      zhLabel: '下载工具',
      enLabel: 'Downloads',
      icon: Icons.downloading_rounded,
      color: Color(0xFF3B82F6),
    ),
    'downloader': CatalogCategoryVisual(
      zhLabel: '下载工具',
      enLabel: 'Downloads',
      icon: Icons.downloading_rounded,
      color: Color(0xFF3B82F6),
    ),
    'networking': CatalogCategoryVisual(
      zhLabel: '网络与穿透',
      enLabel: 'Networking',
      icon: Icons.hub_rounded,
      color: Color(0xFF6366F1),
    ),
    'network': CatalogCategoryVisual(
      zhLabel: '网络与穿透',
      enLabel: 'Network',
      icon: Icons.hub_rounded,
      color: Color(0xFF6366F1),
    ),
    'security': CatalogCategoryVisual(
      zhLabel: '安全与密钥',
      enLabel: 'Security',
      icon: Icons.shield_rounded,
      color: Color(0xFF8B5CF6),
    ),
    'authentication': CatalogCategoryVisual(
      zhLabel: '身份认证',
      enLabel: 'Authentication',
      icon: Icons.verified_user_rounded,
      color: Color(0xFF8B5CF6),
    ),
    'home-automation': CatalogCategoryVisual(
      zhLabel: '智能家居',
      enLabel: 'Home Automation',
      icon: Icons.home_max_rounded,
      color: Color(0xFFF59E0B),
    ),
    'home': CatalogCategoryVisual(
      zhLabel: '家庭生活',
      enLabel: 'Home',
      icon: Icons.home_rounded,
      color: Color(0xFFF59E0B),
    ),
    'productivity': CatalogCategoryVisual(
      zhLabel: '效率笔记',
      enLabel: 'Productivity',
      icon: Icons.edit_note_rounded,
      color: Color(0xFF06B6D4),
    ),
    'ai': CatalogCategoryVisual(
      zhLabel: 'AI 与智能',
      enLabel: 'AI & ML',
      icon: Icons.auto_awesome_rounded,
      color: Color(0xFFA855F7),
    ),
    'databases': CatalogCategoryVisual(
      zhLabel: '数据库',
      enLabel: 'Databases',
      icon: Icons.storage_rounded,
      color: Color(0xFF64748B),
    ),
    'database': CatalogCategoryVisual(
      zhLabel: '数据库',
      enLabel: 'Database',
      icon: Icons.storage_rounded,
      color: Color(0xFF64748B),
    ),
    'monitoring': CatalogCategoryVisual(
      zhLabel: '监控与日志',
      enLabel: 'Monitoring',
      icon: Icons.monitor_heart_rounded,
      color: Color(0xFF22C55E),
    ),
    'cameras': CatalogCategoryVisual(
      zhLabel: '安防监控',
      enLabel: 'Cameras',
      icon: Icons.videocam_rounded,
      color: Color(0xFFEF4444),
    ),
    'financial': CatalogCategoryVisual(
      zhLabel: '记账财务',
      enLabel: 'Financial',
      icon: Icons.account_balance_wallet_rounded,
      color: Color(0xFF10B981),
    ),
    'finance': CatalogCategoryVisual(
      zhLabel: '记账财务',
      enLabel: 'Finance',
      icon: Icons.account_balance_wallet_rounded,
      color: Color(0xFF10B981),
    ),
    'developer': CatalogCategoryVisual(
      zhLabel: '开发工具',
      enLabel: 'Developer',
      icon: Icons.code_rounded,
      color: Color(0xFF0284C7),
    ),
    'development': CatalogCategoryVisual(
      zhLabel: '开发工具',
      enLabel: 'Development',
      icon: Icons.code_rounded,
      color: Color(0xFF0284C7),
    ),
    'games': CatalogCategoryVisual(
      zhLabel: '游戏服务',
      enLabel: 'Games',
      icon: Icons.sports_esports_rounded,
      color: Color(0xFFF97316),
    ),
    'gaming': CatalogCategoryVisual(
      zhLabel: '游戏服务',
      enLabel: 'Gaming',
      icon: Icons.sports_esports_rounded,
      color: Color(0xFFF97316),
    ),
    'books': CatalogCategoryVisual(
      zhLabel: '电子书库',
      enLabel: 'Books',
      icon: Icons.menu_book_rounded,
      color: Color(0xFFD97706),
    ),
    'music': CatalogCategoryVisual(
      zhLabel: '音乐库',
      enLabel: 'Music',
      icon: Icons.music_note_rounded,
      color: Color(0xFFEC4899),
    ),
    'communication': CatalogCategoryVisual(
      zhLabel: '即时通讯',
      enLabel: 'Communication',
      icon: Icons.forum_rounded,
      color: Color(0xFF3B82F6),
    ),
    'tools': CatalogCategoryVisual(
      zhLabel: '实用工具',
      enLabel: 'Tools',
      icon: Icons.build_rounded,
      color: Color(0xFF475569),
    ),
    'utilities': CatalogCategoryVisual(
      zhLabel: '实用工具',
      enLabel: 'Utilities',
      icon: Icons.widgets_rounded,
      color: Color(0xFF475569),
    ),
    'web': CatalogCategoryVisual(
      zhLabel: '网页服务',
      enLabel: 'Web',
      icon: Icons.language_rounded,
      color: Color(0xFF0EA5E9),
    ),
    'cloud': CatalogCategoryVisual(
      zhLabel: '私有云盘',
      enLabel: 'Cloud',
      icon: Icons.cloud_rounded,
      color: Color(0xFF0284C7),
    ),
    'analytics': CatalogCategoryVisual(
      zhLabel: '数据分析',
      enLabel: 'Analytics',
      icon: Icons.analytics_rounded,
      color: Color(0xFF6366F1),
    ),
    'education': CatalogCategoryVisual(
      zhLabel: '学习知识',
      enLabel: 'Education',
      icon: Icons.school_rounded,
      color: Color(0xFF0D9488),
    ),
    'custom': CatalogCategoryVisual(
      zhLabel: '自定义应用',
      enLabel: 'Custom',
      icon: Icons.tune_rounded,
      color: Color(0xFF6366F1),
    ),
    'fitness': CatalogCategoryVisual(
      zhLabel: '运动健身',
      enLabel: 'Fitness',
      icon: Icons.fitness_center_rounded,
      color: Color(0xFF10B981),
    ),
    'health': CatalogCategoryVisual(
      zhLabel: '健康医疗',
      enLabel: 'Health',
      icon: Icons.favorite_rounded,
      color: Color(0xFFF43F5E),
    ),
    'management': CatalogCategoryVisual(
      zhLabel: '运维管理',
      enLabel: 'Management',
      icon: Icons.admin_panel_settings_rounded,
      color: Color(0xFF0284C7),
    ),
    'social': CatalogCategoryVisual(
      zhLabel: '社交与社区',
      enLabel: 'Social',
      icon: Icons.groups_rounded,
      color: Color(0xFFEC4899),
    ),
    'others': CatalogCategoryVisual(
      zhLabel: '其他应用',
      enLabel: 'Others',
      icon: Icons.more_horiz_rounded,
      color: Color(0xFF64748B),
    ),
    'other': CatalogCategoryVisual(
      zhLabel: '其他应用',
      enLabel: 'Others',
      icon: Icons.more_horiz_rounded,
      color: Color(0xFF64748B),
    ),
  };

  static const CatalogCategoryVisual _fallback = CatalogCategoryVisual(
    zhLabel: '社区工具',
    enLabel: 'Utilities',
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
      zhLabel: rawCategory.trim(),
      enLabel: rawCategory.trim(),
      icon: _fallback.icon,
      color: _fallback.color,
    );
  }

  static String localizedLabel(String rawCategory, {required bool isZh}) {
    final key = rawCategory.trim().toLowerCase().replaceAll('_', '-');
    final exact = _catalog[key];
    if (exact != null) return exact.label(isZh: isZh);
    for (final entry in _catalog.entries) {
      if (key.contains(entry.key)) {
        return entry.value.label(isZh: isZh);
      }
    }
    if (rawCategory.trim().isEmpty) return _fallback.label(isZh: isZh);
    final raw = rawCategory.trim();
    return raw[0].toUpperCase() + raw.substring(1);
  }
}

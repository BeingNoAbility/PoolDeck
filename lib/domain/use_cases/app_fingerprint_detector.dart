import 'package:pooldeck/data/models/truenas_dtos.dart';

/// Life-scenario categories for PoolDeck's Personal Cloud Services hub.
enum CloudServiceCategory {
  remoteAccess,
  photoLibrary,
  mediaCenter,
  encryptedPeerBackup,
  webFiles,
  /// Read-only recognition category for monitoring, reverse-proxy, security &
  /// self-hosted ops stacks (no opinionated install wizard in PoolDeck).
  opsAndSecurity,
}

/// An existing TrueNAS app matched to a known personal-cloud scenario via
/// container image fingerprinting or instance name heuristics.
class DetectedAppMatch {
  const DetectedAppMatch({
    required this.app,
    required this.fingerprintId,
    required this.displayLabel,
    required this.category,
    required this.matchedByImage,
  });

  final InstalledAppDto app;
  final String fingerprintId;
  final String displayLabel;
  final CloudServiceCategory category;
  final bool matchedByImage;

  /// True if the app appears to come from TrueNAS's official catalog rather
  /// than PoolDeck's Custom Compose deployment.
  bool get isCatalogInstall => !app.customApp;
}

class _FingerprintRule {
  const _FingerprintRule({
    required this.id,
    required this.displayLabel,
    required this.category,
    required this.imageTokens,
    required this.nameTokens,
  });

  final String id;
  final String displayLabel;
  final CloudServiceCategory category;
  final List<String> imageTokens;
  final List<String> nameTokens;
}

/// Identifies existing TrueNAS apps (whether installed from the TrueNAS catalog
/// or multi-service hand-written Compose stacks) so PoolDeck adopts them cleanly
/// instead of prompting veteran users to install duplicate conflicting stacks.
class AppFingerprintDetector {
  const AppFingerprintDetector();

  static const List<_FingerprintRule> _rules = [
    // --- Remote Access ---
    _FingerprintRule(
      id: 'tailscale',
      displayLabel: 'Tailscale',
      category: CloudServiceCategory.remoteAccess,
      imageTokens: ['tailscale/tailscale'],
      nameTokens: ['tailscale'],
    ),
    _FingerprintRule(
      id: 'zerotier',
      displayLabel: 'ZeroTier',
      category: CloudServiceCategory.remoteAccess,
      imageTokens: ['zerotier/zerotier', 'zyclonite/zerotier'],
      nameTokens: ['zerotier'],
    ),
    _FingerprintRule(
      id: 'wireguard',
      displayLabel: 'WireGuard (wg-easy)',
      category: CloudServiceCategory.remoteAccess,
      imageTokens: ['wg-easy/wg-easy', 'linuxserver/wireguard'],
      nameTokens: ['wg-easy', 'wireguard'],
    ),
    _FingerprintRule(
      id: 'cloudflared',
      displayLabel: 'Cloudflare Tunnel',
      category: CloudServiceCategory.remoteAccess,
      imageTokens: ['cloudflare/cloudflared'],
      nameTokens: ['cloudflared'],
    ),
    _FingerprintRule(
      id: 'frp',
      displayLabel: 'FRP Tunnel',
      category: CloudServiceCategory.remoteAccess,
      imageTokens: ['fatedier/frps', 'fatedier/frpc', 'snowdreamtech/frp'],
      nameTokens: ['frps', 'frpc'],
    ),
    // --- Photo Library ---
    _FingerprintRule(
      id: 'immich',
      displayLabel: 'Immich',
      category: CloudServiceCategory.photoLibrary,
      imageTokens: ['immich-app/immich-server', 'immich_server'],
      nameTokens: ['immich'],
    ),
    _FingerprintRule(
      id: 'photoprism',
      displayLabel: 'PhotoPrism',
      category: CloudServiceCategory.photoLibrary,
      imageTokens: ['photoprism/photoprism'],
      nameTokens: ['photoprism'],
    ),
    // --- Home Theater / Media ---
    _FingerprintRule(
      id: 'jellyfin',
      displayLabel: 'Jellyfin',
      category: CloudServiceCategory.mediaCenter,
      imageTokens: [
        'jellyfin/jellyfin',
        'linuxserver/jellyfin',
        'nyanmisaka/jellyfin',
      ],
      nameTokens: ['jellyfin'],
    ),
    _FingerprintRule(
      id: 'plex',
      displayLabel: 'Plex',
      category: CloudServiceCategory.mediaCenter,
      imageTokens: ['plexinc/pms-docker', 'linuxserver/plex'],
      nameTokens: ['plex'],
    ),
    _FingerprintRule(
      id: 'emby',
      displayLabel: 'Emby',
      category: CloudServiceCategory.mediaCenter,
      imageTokens: ['emby/embyserver', 'linuxserver/emby'],
      nameTokens: ['emby'],
    ),
    // --- Encrypted Peer Backup ---
    _FingerprintRule(
      id: 'syncthing',
      displayLabel: 'Syncthing',
      category: CloudServiceCategory.encryptedPeerBackup,
      imageTokens: ['syncthing/syncthing', 'linuxserver/syncthing'],
      nameTokens: ['syncthing'],
    ),
    _FingerprintRule(
      id: 'resilio',
      displayLabel: 'Resilio Sync',
      category: CloudServiceCategory.encryptedPeerBackup,
      imageTokens: ['linuxserver/resilio-sync', 'resilio/sync'],
      nameTokens: ['resilio'],
    ),
    // --- Web Files & Personal Vaults ---
    _FingerprintRule(
      id: 'filebrowser',
      displayLabel: 'FileBrowser',
      category: CloudServiceCategory.webFiles,
      imageTokens: ['filebrowser/filebrowser', 'gtsteffaniak/filebrowser'],
      nameTokens: ['filebrowser'],
    ),
    _FingerprintRule(
      id: 'openlist',
      displayLabel: 'OpenList / AList',
      category: CloudServiceCategory.webFiles,
      imageTokens: ['openlistteam/openlist', 'xhofe/alist'],
      nameTokens: ['openlist', 'alist'],
    ),
    _FingerprintRule(
      id: 'vaultwarden',
      displayLabel: 'Vaultwarden',
      category: CloudServiceCategory.webFiles,
      imageTokens: ['vaultwarden/server'],
      nameTokens: ['vaultwarden', 'bitwarden'],
    ),
    // --- Read-Only Ops, Monitoring & Networking Recognition ---
    _FingerprintRule(
      id: 'scrutiny',
      displayLabel: 'Scrutiny (S.M.A.R.T.)',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['analogj/scrutiny'],
      nameTokens: ['scrutiny'],
    ),
    _FingerprintRule(
      id: 'dozzle',
      displayLabel: 'Dozzle Logs',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['amir20/dozzle'],
      nameTokens: ['dozzle'],
    ),
    _FingerprintRule(
      id: 'netdata',
      displayLabel: 'Netdata',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['netdata/netdata'],
      nameTokens: ['netdata'],
    ),
    _FingerprintRule(
      id: 'portainer',
      displayLabel: 'Portainer',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['portainer/portainer'],
      nameTokens: ['portainer'],
    ),
    _FingerprintRule(
      id: 'caddy',
      displayLabel: 'Caddy Proxy',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['caddy:', '/caddy'],
      nameTokens: ['caddy'],
    ),
    _FingerprintRule(
      id: 'adguard',
      displayLabel: 'AdGuard Home',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['adguard/adguardhome'],
      nameTokens: ['adguard'],
    ),
    _FingerprintRule(
      id: 'ntfy',
      displayLabel: 'ntfy Alerts',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['binwiederhier/ntfy'],
      nameTokens: ['ntfy'],
    ),
    _FingerprintRule(
      id: 'apprise',
      displayLabel: 'Apprise Alerts',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['caronc/apprise'],
      nameTokens: ['apprise'],
    ),
    _FingerprintRule(
      id: 'qbittorrent',
      displayLabel: 'qBittorrent',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['linuxserver/qbittorrent', 'qbittorrent'],
      nameTokens: ['qbittorrent'],
    ),
    _FingerprintRule(
      id: 'sunpanel',
      displayLabel: 'Sun-Panel',
      category: CloudServiceCategory.opsAndSecurity,
      imageTokens: ['hslr/sun-panel'],
      nameTokens: ['sun-panel'],
    ),
  ];

  /// Returns all detected service matches across [apps], including multiple
  /// services bundled inside a single multi-container Compose stack.
  List<DetectedAppMatch> detectAll(List<InstalledAppDto> apps) {
    final matches = <DetectedAppMatch>[];
    for (final app in apps) {
      matches.addAll(detectMatchesForApp(app));
    }
    return matches;
  }

  /// Detects every recognized service running inside [app] (multi-match for
  /// bundled multi-container Compose stacks, with stopped-app name fallback).
  List<DetectedAppMatch> detectMatchesForApp(InstalledAppDto app) {
    final lowerImages =
        app.containerImages.map((e) => e.toLowerCase()).toList();
    final lowerName = app.name.toLowerCase();
    final found = <DetectedAppMatch>[];
    final seenRuleIds = <String>{};

    // 1. Authoritative container image fingerprint scan across ALL containers
    for (final rule in _rules) {
      final matchedImg = lowerImages.any(
        (img) => rule.imageTokens.any(
          (tok) => img == tok || img.contains(tok),
        ),
      );
      if (matchedImg && seenRuleIds.add(rule.id)) {
        found.add(
          DetectedAppMatch(
            app: app,
            fingerprintId: rule.id,
            displayLabel: rule.displayLabel,
            category: rule.category,
            matchedByImage: true,
          ),
        );
      }
    }

    if (found.isNotEmpty) return found;

    // 2. Fallback to app instance name (crucial when app is STOPPED and
    //    TrueNAS omits active_workloads.container_details).
    for (final rule in _rules) {
      if (rule.nameTokens.any(lowerName.contains) && seenRuleIds.add(rule.id)) {
        found.add(
          DetectedAppMatch(
            app: app,
            fingerprintId: rule.id,
            displayLabel: rule.displayLabel,
            category: rule.category,
            matchedByImage: false,
          ),
        );
      }
    }

    return found;
  }

  /// Convenience single-match lookup (returns the first match for [app]).
  DetectedAppMatch? detectSingle(InstalledAppDto app) {
    final all = detectMatchesForApp(app);
    return all.isEmpty ? null : all.first;
  }

  List<DetectedAppMatch> matchesForCategory(
    List<InstalledAppDto> apps,
    CloudServiceCategory category,
  ) {
    return detectAll(apps).where((m) => m.category == category).toList();
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';

/// Backend engine used to deploy a core home-cloud scenario.
enum AppInstallBackend {
  /// Delegates to TrueNAS's own Official App Catalog (`app.create` with
  /// `custom_app: false`), inheriting official DB migrations, upgrades & rollbacks.
  officialCatalog,

  /// Deploys a PoolDeck externalized Custom Docker Compose template
  /// (`app.create` with `custom_app: true`) for deep linkage or CN-specific apps.
  customCompose,
}

/// Core home-cloud scenario identifiers supported by PoolDeck.
enum CuratedAppId {
  tailscale,
  zerotier,
  immich,
  photoprism,
  jellyfin,
  qbittorrent,
  syncthing,
  filebrowser,
  openlist,
}

/// Declarative descriptor for a PoolDeck core home-cloud scenario.
class CuratedAppTemplate {
  const CuratedAppTemplate({
    required this.id,
    required this.category,
    required this.defaultAppName,
    required this.displayName,
    required this.pinnedImage,
    required this.needsMediaFolder,
    required this.needsAuthKey,
    this.installBackend = AppInstallBackend.customCompose,
    this.officialCatalogName,
    this.officialCatalogTrain = 'community',
    this.officialStorageSlot,
    this.officialAdditionalMountPath,
    this.isPrimaryCoreScenario = true,
    this.needsZeroTierNetworkId = false,
    this.supportsSyncthingPairing = false,
    this.defaultPort,
    this.serviceRunAsUid,
    this.serviceRunAsGid,
    this.officialClientHint = '',
    this.bestForEn = '',
    this.bestForZh = '',
  });

  final CuratedAppId id;
  final CloudServiceCategory category;
  final String defaultAppName;
  final String displayName;
  final String pinnedImage;
  final bool needsMediaFolder;
  final bool needsAuthKey;
  final AppInstallBackend installBackend;
  final String? officialCatalogName;
  final String officialCatalogTrain;
  final String? officialStorageSlot;
  final String? officialAdditionalMountPath;
  final bool isPrimaryCoreScenario;
  final bool needsZeroTierNetworkId;
  final bool supportsSyncthingPairing;
  final int? defaultPort;

  /// Non-root UID/GID used by this container when accessing mounted spaces
  /// (e.g. Syncthing runs as TrueNAS `apps` 568:568). When non-null, PoolDeck
  /// automatically merges a non-destructive NFSv4 ACE so the container never
  /// hits `Permission denied` on PoolDeck-created shared spaces.
  final int? serviceRunAsUid;
  final int? serviceRunAsGid;
  final String officialClientHint;
  final String bestForEn;
  final String bestForZh;

  bool get prefersOfficialCatalog =>
      installBackend == AppInstallBackend.officialCatalog &&
      (officialCatalogName?.isNotEmpty ?? false);
}

/// User inputs for deploying a curated Custom Docker Compose app onto TrueNAS 25.04+.
class CuratedAppDeployRequest {
  const CuratedAppDeployRequest({
    required this.templateId,
    required this.appName,
    this.dataMountPath,
    this.hostPort,
    this.tailscaleAuthKey,
    this.tailscaleHostname = 'truenas-pooldeck',
    this.tailscaleAdvertiseExitNode = false,
    this.zeroTierNetworkId,
    this.syncthingApiKey,
    this.enableHardwareTranscoding = false,
    this.timezone = 'UTC',
  });

  final CuratedAppId templateId;
  final String appName;
  final String? dataMountPath;
  final int? hostPort;
  final String? tailscaleAuthKey;
  final String tailscaleHostname;
  final bool tailscaleAdvertiseExitNode;
  final String? zeroTierNetworkId;
  final String? syncthingApiKey;
  final bool enableHardwareTranscoding;
  final String timezone;
}

/// Normalized host + port parsed from a user-entered Tailscale MagicDNS / IP / URL.
class NormalizedRemoteEndpoint {
  const NormalizedRemoteEndpoint({
    required this.host,
    required this.port,
  });

  final String host;
  final int port;
}

/// Validation + generated Compose bundle for an audited Custom Compose deployment.
class CuratedAppBuildResult {
  const CuratedAppBuildResult({
    required this.isValid,
    this.errorReason,
    this.sanitizedAppName = '',
    this.composeYaml = '',
    this.redactedPreviewYaml = '',
    this.generatedApiKey,
    this.generatedCredentials = const {},
  });

  final bool isValid;
  final String? errorReason;
  final String sanitizedAppName;
  final String composeYaml;
  final String redactedPreviewYaml;

  /// Generated or user-supplied Syncthing GUI/REST API key (stored locally by
  /// PoolDeck so the encrypted peer pairing panel works out of the box).
  final String? generatedApiKey;

  /// Initial login credentials generated for this deployment (e.g. FileBrowser
  /// or PhotoPrism admin password) so PoolDeck can present them once in the
  /// post-install Connection & Credentials Card with 1-click copy.
  final Map<String, String> generatedCredentials;
}

/// Generates security-audited, version-pinned Custom Docker Compose stacks
/// directly targeting TrueNAS 25.04+/26.x `app.create(custom_app: true)`,
/// organized by everyday home-cloud scenarios.
class CuratedAppsUseCase {
  const CuratedAppsUseCase();

  static final RegExp _validAppNameRegex =
      RegExp(r'^[a-z]([-a-z0-9]*[a-z0-9])?$');
  static final RegExp _validZeroTierNetworkRegex =
      RegExp(r'^[0-9a-fA-F]{16}$');

  static List<CuratedAppTemplate>? _assetLoadedScenarios;

  /// Parses external declarative `assets/templates/core_scenarios.json` text.
  static List<CuratedAppTemplate> parseCoreScenariosJson(String jsonSource) {
    final decoded = jsonDecode(jsonSource) as Map<String, dynamic>;
    final rawList = decoded['scenarios'] as List? ?? const [];
    final parsed = <CuratedAppTemplate>[];
    for (final item in rawList.whereType<Map>()) {
      final idStr = item['id']?.toString() ?? '';
      final id = CuratedAppId.values.cast<CuratedAppId?>().firstWhere(
            (e) => e?.name == idStr,
            orElse: () => null,
          );
      if (id == null) continue;
      final catStr = item['category']?.toString() ?? 'webFiles';
      final cat = CloudServiceCategory.values.firstWhere(
        (c) => c.name == catStr,
        orElse: () => CloudServiceCategory.webFiles,
      );
      final backendStr = item['installBackend']?.toString() ?? 'customCompose';
      final backend = backendStr == 'officialCatalog'
          ? AppInstallBackend.officialCatalog
          : AppInstallBackend.customCompose;
      parsed.add(
        CuratedAppTemplate(
          id: id,
          category: cat,
          defaultAppName: item['defaultAppName']?.toString() ?? id.name,
          displayName: item['displayName']?.toString() ?? id.name,
          pinnedImage: item['pinnedImage']?.toString() ?? '',
          needsMediaFolder: item['needsMediaFolder'] as bool? ?? false,
          needsAuthKey: item['needsAuthKey'] as bool? ?? false,
          installBackend: backend,
          officialCatalogName: item['officialCatalogName']?.toString(),
          officialCatalogTrain:
              item['officialCatalogTrain']?.toString() ?? 'community',
          officialStorageSlot: item['officialStorageSlot']?.toString(),
          officialAdditionalMountPath:
              item['officialAdditionalMountPath']?.toString(),
          isPrimaryCoreScenario: true,
          needsZeroTierNetworkId:
              item['needsZeroTierNetworkId'] as bool? ?? false,
          supportsSyncthingPairing:
              item['supportsSyncthingPairing'] as bool? ?? false,
          defaultPort: (item['defaultPort'] as num?)?.toInt(),
          serviceRunAsUid: (item['serviceRunAsUid'] as num?)?.toInt(),
          serviceRunAsGid: (item['serviceRunAsGid'] as num?)?.toInt(),
          officialClientHint: item['officialClientHint']?.toString() ?? '',
          bestForEn: item['bestForEn']?.toString() ?? '',
          bestForZh: item['bestForZh']?.toString() ?? '',
        ),
      );
    }
    return parsed;
  }

  /// Loads `assets/templates/core_scenarios.json` into memory once at runtime.
  static Future<void> ensureExternalScenariosLoaded({
    AssetBundle? bundle,
  }) async {
    if (_assetLoadedScenarios != null) return;
    try {
      final raw = await (bundle ?? rootBundle)
          .loadString('assets/templates/core_scenarios.json');
      final parsed = parseCoreScenariosJson(raw);
      if (parsed.isNotEmpty) {
        _assetLoadedScenarios = parsed;
      }
    } catch (_) {
      // Keep built-in synchronous fallback table intact for headless unit tests.
    }
  }

  /// Primary core home scenarios shown in the "精选场景" tab (strictly <= 8).
  List<CuratedAppTemplate> get coreScenarios =>
      _assetLoadedScenarios ??
      catalog.where((t) => t.isPrimaryCoreScenario).toList(growable: false);

  static const List<CuratedAppTemplate> catalog = [
    CuratedAppTemplate(
      id: CuratedAppId.immich,
      category: CloudServiceCategory.photoLibrary,
      installBackend: AppInstallBackend.officialCatalog,
      officialCatalogName: 'immich',
      officialCatalogTrain: 'community',
      officialStorageSlot: 'data',
      defaultAppName: 'immich',
      displayName: 'Immich',
      pinnedImage: 'ghcr.io/immich-app/immich-server:v1.132.3',
      needsMediaFolder: true,
      needsAuthKey: false,
      defaultPort: 2283,
      officialClientHint:
          'Download the official Immich mobile app and enter http://<NAS-IP>:30041',
      bestForEn:
          'Closest to iCloud / Google Photos — powered by Official TrueNAS Catalog',
      bestForZh: '最像手机原生相册与 Google Photos，底层走 TrueNAS 官方目录，省心享受官方升级与回滚',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.jellyfin,
      category: CloudServiceCategory.mediaCenter,
      installBackend: AppInstallBackend.officialCatalog,
      officialCatalogName: 'jellyfin',
      officialCatalogTrain: 'community',
      officialAdditionalMountPath: '/media',
      defaultAppName: 'jellyfin',
      displayName: 'Jellyfin',
      pinnedImage: 'jellyfin/jellyfin:10.10.7',
      needsMediaFolder: true,
      needsAuthKey: false,
      defaultPort: 8096,
      officialClientHint:
          'Connect via Infuse, Swiftfin, Findroid, or Jellyfin TV at http://<NAS-IP>:30013',
      bestForEn:
          '100% open-source home theater with hardware transcoding — powered by Official TrueNAS Catalog',
      bestForZh: '100% 开源免费核显硬解家庭影院，底层走 TrueNAS 官方目录，适配 Infuse 与智能电视',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.qbittorrent,
      category: CloudServiceCategory.mediaCenter,
      installBackend: AppInstallBackend.officialCatalog,
      officialCatalogName: 'qbittorrent',
      officialCatalogTrain: 'community',
      officialStorageSlot: 'downloads',
      defaultAppName: 'qbittorrent',
      displayName: 'qBittorrent',
      pinnedImage: 'lscr.io/linuxserver/qbittorrent:5.0.4',
      needsMediaFolder: true,
      needsAuthKey: false,
      defaultPort: 8080,
      serviceRunAsUid: 568,
      serviceRunAsGid: 568,
      officialClientHint:
          'Open http://<NAS-IP>:30024 in your browser and check Live Container Logs for the initial password.',
      bestForEn:
          'Clean BT/PT download engine mounted into your NAS space — powered by Official TrueNAS Catalog',
      bestForZh: '干净省心的 BT/PT 下载引擎，直挂共享空间，底层走 TrueNAS 官方目录',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.tailscale,
      category: CloudServiceCategory.remoteAccess,
      defaultAppName: 'tailscale',
      displayName: 'Tailscale',
      pinnedImage: 'tailscale/tailscale:v1.80.3',
      needsMediaFolder: false,
      needsAuthKey: true,
      officialClientHint:
          'Install Tailscale on iOS/Android/Mac/Windows & sign in with the same account.',
      bestForEn: 'Easiest 1-click P2P setup & smoothest mobile apps',
      bestForZh: '开箱最省心、手机端体验最顺滑（零中转费）',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.zerotier,
      category: CloudServiceCategory.remoteAccess,
      defaultAppName: 'zerotier',
      displayName: 'ZeroTier',
      pinnedImage: 'zerotier/zerotier:1.14.2',
      needsMediaFolder: false,
      needsAuthKey: false,
      needsZeroTierNetworkId: true,
      officialClientHint:
          'Authorize this NAS in my.zerotier.com, then enter its ZeroTier IP in PoolDeck Remote Endpoint.',
      bestForEn: 'Supports custom Moon relays & flexible L2 virtual LANs',
      bestForZh: '支持自建 Moon 加速节点与虚拟二层局域网，适合复杂网络',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.syncthing,
      category: CloudServiceCategory.encryptedPeerBackup,
      defaultAppName: 'syncthing',
      displayName: 'Syncthing',
      pinnedImage: 'syncthing/syncthing:1.29.2',
      needsMediaFolder: true,
      needsAuthKey: false,
      supportsSyncthingPairing: true,
      defaultPort: 8384,
      serviceRunAsUid: 568,
      serviceRunAsGid: 568,
      officialClientHint:
          'Pair directly in PoolDeck "Encrypted Friend Backup" panel or open http://<NAS-IP>:8384',
      bestForEn:
          'Zero-cost off-site 3-2-1 backup with friend NAS — full content & filename encryption',
      bestForZh: '零云费好友异地互助容灾：端到端内容加密 + 文件名混淆，对方完全看不见',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.filebrowser,
      category: CloudServiceCategory.webFiles,
      defaultAppName: 'filebrowser',
      displayName: 'FileBrowser',
      pinnedImage: 'filebrowser/filebrowser:v2.32.0',
      needsMediaFolder: true,
      needsAuthKey: false,
      defaultPort: 8085,
      officialClientHint:
          'Open http://<NAS-IP>:8085 in any browser and sign in with the generated admin password shown after install.',
      bestForEn: 'Ultra-lightweight web file explorer & temporary share links',
      bestForZh: '超轻量网页文件管理与临时分享，不占内存开箱即用',
    ),
    CuratedAppTemplate(
      id: CuratedAppId.openlist,
      category: CloudServiceCategory.webFiles,
      defaultAppName: 'openlist',
      displayName: 'OpenList',
      pinnedImage: 'openlistteam/openlist:v4.0.0',
      needsMediaFolder: true,
      needsAuthKey: false,
      defaultPort: 5244,
      serviceRunAsUid: 568,
      serviceRunAsGid: 568,
      officialClientHint:
          'Open http://<NAS-IP>:5244 in your browser and check Live Container Logs for the initial admin password.',
      bestForEn:
          'Aggregate cloud drives & WebDAV alongside your local NAS folders in one clean web portal',
      bestForZh: '多网盘聚合与 WebDAV 挂载（中文高频刚需），将本地 NAS 与云盘统一呈现',
    ),
    // Legacy compatibility template (kept out of the <=8 Core Scenarios tab).
    CuratedAppTemplate(
      id: CuratedAppId.photoprism,
      category: CloudServiceCategory.photoLibrary,
      defaultAppName: 'photoprism',
      displayName: 'PhotoPrism',
      pinnedImage: 'photoprism/photoprism:240915',
      needsMediaFolder: true,
      needsAuthKey: false,
      isPrimaryCoreScenario: false,
      defaultPort: 2342,
      officialClientHint:
          'Open http://<NAS-IP>:2342 in any browser (existing folder mounted read-only)',
      bestForEn:
          'Indexes your existing organized photo folders read-only without moving files',
      bestForZh: '适合已有规整老照片目录，只读索引绝不打乱原有目录结构',
    ),
  ];

  CuratedAppTemplate templateFor(CuratedAppId id) {
    final loaded = _assetLoadedScenarios;
    if (loaded != null) {
      for (final t in loaded) {
        if (t.id == id) return t;
      }
    }
    return catalog.firstWhere((t) => t.id == id);
  }

  List<CuratedAppTemplate> templatesForCategory(CloudServiceCategory cat) =>
      coreScenarios.where((t) => t.category == cat).toList(growable: false);

  /// Suggests the first non-colliding host port starting at [preferredPort].
  int suggestAvailablePort(int preferredPort, Set<int> usedPorts) {
    var candidate = preferredPort;
    while (usedPorts.contains(candidate) && candidate < 65500) {
      candidate++;
    }
    return candidate;
  }

  /// Validates inputs and builds both the executable Compose YAML and a
  /// secret-redacted Compose YAML suitable for Dry-Run Preview.
  CuratedAppBuildResult buildCompose(
    CuratedAppDeployRequest req, {
    Set<int> usedPorts = const {},
    String? deterministicSecretOverride,
  }) {
    final template = templateFor(req.templateId);
    final appName = req.appName.trim().toLowerCase();
    if (appName.isEmpty ||
        appName.length > 40 ||
        !_validAppNameRegex.hasMatch(appName)) {
      return const CuratedAppBuildResult(
        isValid: false,
        errorReason:
            'App name must be lowercase letters/numbers/hyphens, starting with a letter.',
      );
    }

    if (template.needsMediaFolder) {
      final path = (req.dataMountPath ?? '').trim();
      if (path.isEmpty || !path.startsWith('/mnt/')) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason:
              'Please choose a valid TrueNAS Shared Space folder (/mnt/...).',
        );
      }
    }

    if (template.defaultPort != null) {
      final port = req.hostPort ?? template.defaultPort!;
      if (port < 1024 || port > 65535) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason: 'Host port must be between 1024 and 65535.',
        );
      }
      if (usedPorts.contains(port)) {
        return CuratedAppBuildResult(
          isValid: false,
          errorReason: 'Port $port is already used by another TrueNAS app.',
        );
      }
    }

    if (template.needsAuthKey) {
      final key = (req.tailscaleAuthKey ?? '').trim();
      if (key.isEmpty || key.length < 10) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason: 'Please paste a valid Tailscale Auth Key (tskey-auth-...).',
        );
      }
    }

    if (template.needsZeroTierNetworkId) {
      final netId = (req.zeroTierNetworkId ?? '').trim();
      if (!_validZeroTierNetworkRegex.hasMatch(netId)) {
        return const CuratedAppBuildResult(
          isValid: false,
          errorReason:
              'ZeroTier Network ID must be a 16-character hex ID (e.g. 8056c2e21c000001).',
        );
      }
    }

    final tz = _sanitizeScalar(req.timezone, fallback: 'UTC');
    final mountPath = _sanitizePath(req.dataMountPath ?? '');
    final port = req.hostPort ?? template.defaultPort ?? 8085;

    switch (req.templateId) {
      case CuratedAppId.tailscale:
        final realKey = _sanitizeScalar(req.tailscaleAuthKey ?? '');
        final maskedKey = realKey.length > 14
            ? '${realKey.substring(0, 10)}***REDACTED***'
            : '***REDACTED***';
        final hostname = _sanitizeScalar(
          req.tailscaleHostname,
          fallback: 'truenas-pooldeck',
        );
        final extraArgs = req.tailscaleAdvertiseExitNode
            ? '--advertise-exit-node'
            : '';
        String renderTailscale(String keyVal) => '''
# managed-by: pooldeck (audited template: tailscale)
services:
  tailscale:
    image: ${template.pinnedImage}
    hostname: "$hostname"
    restart: unless-stopped
    network_mode: host
    cap_add:
      - NET_ADMIN
    devices:
      - /dev/net/tun:/dev/net/tun
    environment:
      - TS_AUTHKEY=$keyVal
      - TS_STATE_DIR=/var/lib/tailscale
      - TS_USERSPACE=false
${extraArgs.isNotEmpty ? '      - TS_EXTRA_ARGS=$extraArgs\n' : ''}    volumes:
      - tailscale-state:/var/lib/tailscale
volumes:
  tailscale-state:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: renderTailscale(realKey),
          redactedPreviewYaml: renderTailscale(maskedKey),
        );

      case CuratedAppId.zerotier:
        final netId = _sanitizeScalar(req.zeroTierNetworkId ?? '').toLowerCase();
        final yaml = '''
# managed-by: pooldeck (audited template: zerotier)
services:
  zerotier:
    image: ${template.pinnedImage}
    restart: unless-stopped
    network_mode: host
    cap_add:
      - NET_ADMIN
    devices:
      - /dev/net/tun:/dev/net/tun
    command: ["$netId"]
    volumes:
      - zerotier-state:/var/lib/zerotier-one
volumes:
  zerotier-state:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: yaml,
          redactedPreviewYaml: yaml,
        );

      case CuratedAppId.filebrowser:
        final adminPass =
            deterministicSecretOverride ?? _generateStrongSecret();
        // Avoid placing plaintext password in Compose `environment:` (persists
        // in `docker inspect` / `/proc/1/environ`). Initialize once in a subshell
        // only when `/database/filebrowser.db` does not yet exist, then unset.
        String renderFileBrowser(String passVal) => '''
# managed-by: pooldeck (audited template: filebrowser)
services:
  filebrowser:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:80"
    environment:
      - TZ=$tz
      - FB_DATABASE=/database/filebrowser.db
      - FB_CONFIG=/config/settings.json
      - FB_ROOT=/srv
      - FB_ADDRESS=0.0.0.0
      - FB_PORT=80
    entrypoint: ["/bin/sh", "-c"]
    command:
      - |
        FB_BIN="\$\$(command -v filebrowser || echo /filebrowser)"
        mkdir -p /database /config
        if [ ! -f /config/settings.json ]; then
          printf '{"port":80,"address":"0.0.0.0","database":"/database/filebrowser.db","root":"/srv"}\\n' > /config/settings.json
        fi
        if [ ! -f /database/filebrowser.db ]; then
          _INIT_PW='$passVal'
          "\$\$FB_BIN" config init -d /database/filebrowser.db -a 0.0.0.0 -p 80 -r /srv &&
          "\$\$FB_BIN" users add admin "\$\$_INIT_PW" -d /database/filebrowser.db --perm.admin
          unset _INIT_PW
        fi
        exec "\$\$FB_BIN" -c /config/settings.json -d /database/filebrowser.db
    volumes:
      - "$mountPath:/srv"
      - filebrowser-db:/database
      - filebrowser-config:/config
volumes:
  filebrowser-db:
  filebrowser-config:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: renderFileBrowser(adminPass),
          redactedPreviewYaml: renderFileBrowser('***AUTO_GENERATED_SECRET***'),
          generatedCredentials: {
            'Username': 'admin',
            'Password': adminPass,
          },
        );

      case CuratedAppId.jellyfin:
        final hwSection = req.enableHardwareTranscoding
            ? '''
    devices:
      - /dev/dri:/dev/dri
'''
            : '';
        final yaml = '''
# managed-by: pooldeck (audited template: jellyfin)
services:
  jellyfin:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:8096"
    environment:
      - TZ=$tz
$hwSection    volumes:
      - "$mountPath:/media:ro"
      - jellyfin-config:/config
      - jellyfin-cache:/cache
volumes:
  jellyfin-config:
  jellyfin-cache:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: yaml,
          redactedPreviewYaml: yaml,
        );

      case CuratedAppId.photoprism:
        final adminPass =
            deterministicSecretOverride ?? _generateStrongSecret();
        String renderPhotoPrism(String passVal) => '''
# managed-by: pooldeck (audited template: photoprism)
services:
  photoprism:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:2342"
    environment:
      - TZ=$tz
      - PHOTOPRISM_ADMIN_USER=admin
      - PHOTOPRISM_ADMIN_PASSWORD=$passVal
      - PHOTOPRISM_PUBLIC=false
      - PHOTOPRISM_READONLY=true
    volumes:
      - "$mountPath:/photoprism/originals:ro"
      - photoprism-storage:/photoprism/storage
volumes:
  photoprism-storage:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: renderPhotoPrism(adminPass),
          redactedPreviewYaml: renderPhotoPrism('***AUTO_GENERATED_SECRET***'),
          generatedCredentials: {
            'Username': 'admin',
            'Password': adminPass,
          },
        );

      case CuratedAppId.syncthing:
        final apiKey = (req.syncthingApiKey != null &&
                req.syncthingApiKey!.trim().isNotEmpty)
            ? _sanitizeScalar(req.syncthingApiKey!)
            : (deterministicSecretOverride ?? _generateStrongSecret());
        String renderSyncthing(String keyVal) => '''
# managed-by: pooldeck (audited template: syncthing)
services:
  syncthing:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:8384"
      - "22000:22000/tcp"
      - "22000:22000/udp"
    environment:
      - PUID=568
      - PGID=568
      - TZ=$tz
      - STGUIADDRESS=0.0.0.0:8384
      - STGUIAPIKEY=$keyVal
      - STNOUPGRADE=1
    healthcheck:
      test: ["CMD-SHELL", "curl -fkLsS -m 2 http://127.0.0.1:8384/rest/noauth/health | grep -q OK || exit 1"]
      interval: 5s
      timeout: 3s
      retries: 6
    volumes:
      # Mount named volume at /var/syncthing (Syncthing's official HOME & VOLUME)
      # BEFORE the data subpath so official entrypoint's chown PUID:PGID HOME
      # grants non-root UID 568 (apps) write ownership over /var/syncthing/config
      # and avoids leaking an anonymous Docker volume.
      - syncthing-config:/var/syncthing
      - "$mountPath:/var/syncthing/data"
volumes:
  syncthing-config:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: renderSyncthing(apiKey),
          redactedPreviewYaml: renderSyncthing('***REDACTED_API_KEY***'),
          generatedApiKey: apiKey,
          generatedCredentials: {
            'REST API Key': apiKey,
          },
        );

      case CuratedAppId.qbittorrent:
        final yaml = '''
# managed-by: pooldeck (offline fallback template: qbittorrent)
services:
  qbittorrent:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:8080"
      - "6881:6881/tcp"
      - "6881:6881/udp"
    environment:
      - PUID=568
      - PGID=568
      - TZ=$tz
      - WEBUI_PORT=8080
    volumes:
      - qbittorrent-config:/config
      - "$mountPath:/downloads"
volumes:
  qbittorrent-config:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: yaml,
          redactedPreviewYaml: yaml,
        );

      case CuratedAppId.openlist:
        final yaml = '''
# managed-by: pooldeck (audited template: openlist)
services:
  openlist:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:5244"
    environment:
      - PUID=568
      - PGID=568
      - UMASK=022
      - TZ=$tz
    volumes:
      - openlist-data:/opt/openlist/data
      - "$mountPath:/nas"
volumes:
  openlist-data:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: yaml,
          redactedPreviewYaml: yaml,
        );

      case CuratedAppId.immich:
        final dbPass = deterministicSecretOverride ?? _generateStrongSecret();
        final mlImage = req.enableHardwareTranscoding
            ? 'ghcr.io/immich-app/immich-machine-learning:v1.132.3-openvino'
            : 'ghcr.io/immich-app/immich-machine-learning:v1.132.3';
        final driSection = req.enableHardwareTranscoding
            ? '''
    devices:
      - /dev/dri:/dev/dri
'''
            : '';
        String renderImmich(String passVal) => '''
# managed-by: pooldeck (audited template: immich)
services:
  immich-server:
    image: ${template.pinnedImage}
    restart: unless-stopped
    ports:
      - "$port:2283"
    environment:
      - TZ=$tz
      - DB_HOSTNAME=database
      - DB_USERNAME=postgres
      - DB_PASSWORD=$passVal
      - DB_DATABASE_NAME=immich
      - REDIS_HOSTNAME=redis
$driSection    volumes:
      - "$mountPath:/usr/src/app/upload"
    depends_on:
      - redis
      - database
  immich-machine-learning:
    image: $mlImage
    restart: unless-stopped
$driSection    volumes:
      - immich-model-cache:/cache
  redis:
    image: docker.io/valkey/valkey:8-alpine
    restart: unless-stopped
  database:
    image: ghcr.io/immich-app/postgres:16-vectorchord0.3.0-pgvectors0.3.0
    restart: unless-stopped
    environment:
      - POSTGRES_PASSWORD=$passVal
      - POSTGRES_USER=postgres
      - POSTGRES_DB=immich
    volumes:
      - immich-pgdata:/var/lib/postgresql/data
volumes:
  immich-model-cache:
  immich-pgdata:
''';
        return CuratedAppBuildResult(
          isValid: true,
          sanitizedAppName: appName,
          composeYaml: renderImmich(dbPass),
          redactedPreviewYaml: renderImmich('***AUTO_GENERATED_SECRET***'),
        );
    }
  }

  /// Normalizes a user-pasted Tailscale MagicDNS hostname, IPv4, IPv6, or URL
  /// into a clean `host` + `port` pair via canonical [EndpointAddress].
  NormalizedRemoteEndpoint? normalizeRemoteEndpoint(
    String rawInput, {
    int defaultPort = 443,
  }) {
    final parsed = EndpointAddress.tryParse(rawInput, defaultPort: defaultPort);
    if (parsed == null || parsed.host.isEmpty) return null;
    // Reject explicit malformed port suffixes such as `host:notaport` or `:99999`.
    final trimmed = rawInput
        .trim()
        .replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '')
        .split('/')
        .first;
    final lastColon = trimmed.lastIndexOf(':');
    if (lastColon > 0 && !trimmed.startsWith('[')) {
      final firstColon = trimmed.indexOf(':');
      if (firstColon == lastColon) {
        final rawPort = int.tryParse(trimmed.substring(lastColon + 1));
        if (rawPort == null || rawPort < 1 || rawPort > 65535) return null;
      }
    }
    return NormalizedRemoteEndpoint(host: parsed.host, port: parsed.port);
  }

  ExecutionPlan buildConfigureAppsPoolPlan(String poolName) {
    return ExecutionPlan(
      title: 'Initialize Docker Apps Engine on "$poolName"',
      summary:
          'Configures TrueNAS official Docker Apps storage on pool "$poolName" (creating hidden system dataset "$poolName/ix-apps").',
      steps: [
        ExecutionStep(
          plainTitle: 'Enable TrueNAS Docker Apps engine on pool "$poolName"',
          rpcMethod: 'docker.update',
          rpcParamsPreview: [
            {'pool': poolName},
          ],
          isDestructive: false,
        ),
      ],
    );
  }

  ExecutionPlan buildDeployAppPlan({
    required CuratedAppTemplate template,
    required CuratedAppBuildResult built,
    String? dataMountPath,
    int? hostPort,
  }) {
    final notes = <String>[];
    if (dataMountPath != null && dataMountPath.isNotEmpty) {
      notes.add(
        'Mounted folder: $dataMountPath (your existing files remain safe in ZFS)',
      );
    }
    if (hostPort != null) {
      notes.add('Access port: $hostPort');
    }
    if (template.id == CuratedAppId.syncthing) {
      notes.add(
        'Security tip: After opening Syncthing WebUI, set a GUI username & password under Actions → Settings → GUI.',
      );
    }

    return ExecutionPlan(
      title: 'Install ${template.displayName} ("${built.sanitizedAppName}")',
      summary:
          'Deploys PoolDeck\'s audited, version-pinned Custom Docker Compose stack directly through TrueNAS middleware without third-party app catalogs.',
      steps: [
        if (template.serviceRunAsUid != null &&
            dataMountPath != null &&
            dataMountPath.startsWith('/mnt/'))
          ExecutionStep(
            plainTitle:
                'Grant app service account (UID ${template.serviceRunAsUid}) access to $dataMountPath',
            rpcMethod: 'filesystem.setacl',
            rpcParamsPreview: [
              {
                'path': dataMountPath,
                'acltype': 'NFS4',
                'append_service_uid': template.serviceRunAsUid,
                'append_service_gid':
                    template.serviceRunAsGid ?? template.serviceRunAsUid,
                'options': {'recursive': true, 'traverse': false},
              },
            ],
            isDestructive: false,
          ),
        ExecutionStep(
          plainTitle:
              'Create Custom Compose app "${built.sanitizedAppName}" (${template.pinnedImage})',
          rpcMethod: 'app.create',
          rpcParamsPreview: [
            {
              'app_name': built.sanitizedAppName,
              'custom_app': true,
              'custom_compose_config_string': built.redactedPreviewYaml,
            },
          ],
          isDestructive: false,
        ),
      ],
      warnings: notes,
    );
  }

  ExecutionPlan buildToggleAppPlan({
    required InstalledAppDto app,
    required bool start,
  }) {
    return ExecutionPlan(
      title: '${start ? 'Start' : 'Stop'} App "${app.name}"',
      summary: start
          ? 'Starts the Docker containers for "${app.name}".'
          : 'Gracefully stops "${app.name}". All files and settings are preserved.',
      steps: [
        ExecutionStep(
          plainTitle: '${start ? 'Start' : 'Stop'} TrueNAS app "${app.name}"',
          rpcMethod: start ? 'app.start' : 'app.stop',
          rpcParamsPreview: [app.name],
          isDestructive: false,
        ),
      ],
    );
  }

  ExecutionPlan buildRedeployAppPlan(InstalledAppDto app) {
    return ExecutionPlan(
      title: 'Restart / Redeploy App "${app.name}"',
      summary:
          'Gracefully restarts the Docker containers for "${app.name}" without deleting any stored data or configuration.',
      steps: [
        ExecutionStep(
          plainTitle: 'Restart TrueNAS app "${app.name}"',
          rpcMethod: 'app.redeploy',
          rpcParamsPreview: [app.name],
          isDestructive: false,
        ),
      ],
    );
  }

  ExecutionPlan buildUpgradeAppPlan(InstalledAppDto app) {
    return ExecutionPlan(
      title: 'Upgrade App "${app.name}"',
      summary:
          'Pulls the latest official app image update for "${app.name}" and recreates its containers while keeping all data volumes intact.',
      steps: [
        ExecutionStep(
          plainTitle: 'Upgrade TrueNAS app "${app.name}"',
          rpcMethod: 'app.upgrade',
          rpcParamsPreview: [app.name],
          isDestructive: false,
        ),
      ],
    );
  }

  ExecutionPlan buildDeleteAppPlan({
    required InstalledAppDto app,
    bool removeImages = false,
  }) {
    return ExecutionPlan(
      title: 'Remove App "${app.name}"',
      summary:
          'Deletes the Docker app container stack "${app.name}" from TrueNAS.',
      steps: [
        ExecutionStep(
          plainTitle: 'Delete TrueNAS app "${app.name}"',
          rpcMethod: 'app.delete',
          rpcParamsPreview: [
            app.name,
            {
              'remove_images': removeImages,
              'remove_ix_volumes': false,
              'force_remove_custom_app': true,
            },
          ],
          isDestructive: true,
        ),
      ],
      warnings: const [
        'The app containers and internal Docker state will be removed.',
        'Your family photos and files stored in Shared Spaces (/mnt/...) will NOT be deleted.',
      ],
    );
  }

  String _sanitizeScalar(String raw, {String fallback = ''}) {
    final cleaned = raw.replaceAll(RegExp(r'''[\r\n\t"'\\#\$]'''), '').trim();
    return cleaned.isEmpty ? fallback : cleaned;
  }

  String _sanitizePath(String raw) {
    return raw.replaceAll(RegExp(r'''[\r\n\t"'\\#\$]'''), '').trim();
  }

  String _generateStrongSecret() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rng = Random.secure();
    return List.generate(24, (_) => chars[rng.nextInt(chars.length)]).join();
  }
}

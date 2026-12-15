import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:pooldeck/data/models/endpoint_address.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/app_fingerprint_detector.dart';

part 'curated_apps_models.dart';
part 'curated_apps_compose_builder.dart';

/// Generates security-audited, version-pinned Custom Docker Compose stacks
/// directly targeting TrueNAS 25.10+/26.x `app.create(custom_app: true)`,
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

  /// Primary core home scenarios shown in the Featured tab (strictly <= 8).
  List<CuratedAppTemplate> get coreScenarios =>
      _assetLoadedScenarios ?? catalog;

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
      bestForZh: '',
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
          'Open-source home theater with hardware transcoding — powered by the Official TrueNAS Catalog',
      bestForZh: '',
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
      bestForZh: '',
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
      bestForZh: '',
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
      bestForZh: '',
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
      bestForZh: '',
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
      bestForZh: '',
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
      bestForZh: '',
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
    return _buildComposeImpl(
      req,
      usedPorts: usedPorts,
      deterministicSecretOverride: deterministicSecretOverride,
    );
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
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanInitDockerTitle,
        {'p0': poolName},
      ),
      summary:
          'Configures TrueNAS official Docker Apps storage on pool "$poolName" (creating hidden system dataset "$poolName/ix-apps").',
      summaryMessage: const LocalizedMessage(
        UseCasePlanL10nKey.ucPlanInitDockerSummary,
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Enable TrueNAS Docker Apps engine on pool "$poolName"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanInitDockerStep,
            {'p0': poolName},
          ),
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
    final noteMessages = <LocalizedMessage>[];
    if (dataMountPath != null && dataMountPath.isNotEmpty) {
      notes.add(
        'Mounted folder: $dataMountPath (your existing files remain safe in ZFS)',
      );
      noteMessages.add(
        LocalizedMessage(
          UseCasePlanL10nKey.ucPlanMountedFolderWarn,
          {'p0': dataMountPath},
        ),
      );
    }
    if (hostPort != null) {
      notes.add('Access port: $hostPort');
      noteMessages.add(
        LocalizedMessage(
          UseCasePlanL10nKey.ucPlanAccessPortWarn,
          {'p0': '$hostPort'},
        ),
      );
    }
    if (template.id == CuratedAppId.syncthing) {
      notes.add(
        'Security tip: After opening Syncthing WebUI, set a GUI username & password under Actions → Settings → GUI.',
      );
    }

    return ExecutionPlan(
      title: 'Install ${template.displayName} ("${built.sanitizedAppName}")',
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanInstallCuratedTitle,
        {'p0': template.displayName, 'p1': built.sanitizedAppName},
      ),
      summary:
          'Deploys PoolDeck\'s audited, version-pinned Custom Docker Compose stack directly through TrueNAS middleware without third-party app catalogs.',
      summaryMessage: const LocalizedMessage(
        UseCasePlanL10nKey.ucPlanInstallCuratedSummary,
      ),
      steps: [
        if (template.serviceRunAsUid != null &&
            dataMountPath != null &&
            dataMountPath.startsWith('/mnt/'))
          ExecutionStep(
            plainTitle:
                'Grant app service account (UID ${template.serviceRunAsUid}) access to $dataMountPath',
            plainTitleMessage: LocalizedMessage(
              UseCasePlanL10nKey.ucPlanGrantAppAclStep,
              {'p0': dataMountPath},
            ),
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
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanInstallCuratedStep,
            {'p0': built.sanitizedAppName},
          ),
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
      warningMessages: noteMessages,
    );
  }

  ExecutionPlan buildToggleAppPlan({
    required InstalledAppDto app,
    required bool start,
  }) {
    return ExecutionPlan(
      title: '${start ? 'Start' : 'Stop'} App "${app.name}"',
      titleMessage: LocalizedMessage(
        start
            ? UseCasePlanL10nKey.ucPlanStartAppTitle
            : UseCasePlanL10nKey.ucPlanStopAppTitle,
        {'p0': app.name},
      ),
      summary: start
          ? 'Starts the Docker containers for "${app.name}".'
          : 'Gracefully stops "${app.name}". All files and settings are preserved.',
      summaryMessage: LocalizedMessage(
        start
            ? UseCasePlanL10nKey.ucPlanStartAppSummary
            : UseCasePlanL10nKey.ucPlanStopAppSummary,
        {'p0': app.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle: '${start ? 'Start' : 'Stop'} TrueNAS app "${app.name}"',
          plainTitleMessage: LocalizedMessage(
            start
                ? UseCasePlanL10nKey.ucPlanStartAppStep
                : UseCasePlanL10nKey.ucPlanStopAppStep,
            {'p0': app.name},
          ),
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
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRestartAppTitle,
        {'p0': app.name},
      ),
      summary:
          'Gracefully restarts the Docker containers for "${app.name}" without deleting any stored data or configuration.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRestartAppSummary,
        {'p0': app.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Restart TrueNAS app "${app.name}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanRestartAppStep,
            {'p0': app.name},
          ),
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
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpgradeAppTitle,
        {'p0': app.name},
      ),
      summary:
          'Pulls the latest official app image update for "${app.name}" and recreates its containers while keeping all data volumes intact.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanUpgradeAppSummary,
        {'p0': app.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Upgrade TrueNAS app "${app.name}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanUpgradeAppStep,
            {'p0': app.name},
          ),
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
      titleMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRemoveAppTitle,
        {'p0': app.name},
      ),
      summary:
          'Deletes the Docker app container stack "${app.name}" from TrueNAS.',
      summaryMessage: LocalizedMessage(
        UseCasePlanL10nKey.ucPlanRemoveAppSummary,
        {'p0': app.name},
      ),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete TrueNAS app "${app.name}"',
          plainTitleMessage: LocalizedMessage(
            UseCasePlanL10nKey.ucPlanRemoveAppStep,
            {'p0': app.name},
          ),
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

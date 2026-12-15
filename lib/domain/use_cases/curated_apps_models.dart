part of 'curated_apps_use_case.dart';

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

  LocalizedMessage get bestForMessage => switch (id) {
        CuratedAppId.immich =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForImmich),
        CuratedAppId.jellyfin =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForJellyfin),
        CuratedAppId.qbittorrent =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForQbittorrent),
        CuratedAppId.tailscale =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForTailscale),
        CuratedAppId.zerotier =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForZerotier),
        CuratedAppId.syncthing =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForSyncthing),
        CuratedAppId.filebrowser =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForFilebrowser),
        CuratedAppId.openlist =>
          const LocalizedMessage(DomainModelL10nKey.curatedBestForOpenlist),
      };

  bool get prefersOfficialCatalog =>
      installBackend == AppInstallBackend.officialCatalog &&
      (officialCatalogName?.isNotEmpty ?? false);
}

/// User inputs for deploying a curated Custom Docker Compose app onto TrueNAS 25.10+.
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


// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'PoolDeck';

  @override
  String get appTagline => 'Plain-language local control deck for TrueNAS';

  @override
  String get navOverview => 'Overview';

  @override
  String get navSpaces => 'Spaces';

  @override
  String get navApps => 'Apps';

  @override
  String get navDevice => 'Manage';

  @override
  String get navStorage => 'Storage';

  @override
  String get navSettings => 'Preferences';

  @override
  String get onboardingWelcomeTitle => 'Meet PoolDeck';

  @override
  String get onboardingWelcomeSubtitle =>
      'Manage your official TrueNAS 25.04+ server in plain English — 100% local, zero OS changes, full official updates.';

  @override
  String get onboardingScanLan => 'Scan Local Network';

  @override
  String get onboardingScanning => 'Scanning your local network for TrueNAS...';

  @override
  String get onboardingNoDevicesFound =>
      'No TrueNAS discovered automatically. You can enter its IP or hostname directly.';

  @override
  String get onboardingDiscoveredServers => 'Discovered on Local Network';

  @override
  String get onboardingManualEntry => 'Connect Manually';

  @override
  String get onboardingHostLabel => 'LAN IP or Hostname';

  @override
  String get onboardingHostHint => 'e.g. 192.168.1.50 or truenas.local';

  @override
  String get onboardingRemoteHostLabel =>
      'Remote Address (Optional — VPN IP / Domain / DDNS)';

  @override
  String get onboardingRemoteHostHint =>
      'e.g. 100.x.x.x or nas.example.com:8443';

  @override
  String get onboardingUseHttps => 'Use encrypted HTTPS / WSS (recommended)';

  @override
  String get onboardingAuthModePassword => 'Password Login';

  @override
  String get onboardingAuthModeApiKey => 'API Key';

  @override
  String get onboardingUsernameLabel => 'Admin Username';

  @override
  String get onboardingPasswordLabel => 'Password';

  @override
  String get onboardingApiKeyLabel => 'TrueNAS API Key';

  @override
  String get onboardingApiKeyHint => '1-xxxxxxxxxxxxxxxx...';

  @override
  String get onboardingPasswordNote =>
      'Your password is used once to mint a dedicated API key for this device and is never stored.';

  @override
  String get onboardingConnectButton => 'Connect to NAS';

  @override
  String get onboardingTryDemoButton => 'Try Built-in Demo NAS';

  @override
  String get onboardingDemoSubtitle =>
      'Explore PoolDeck instantly against a local simulated TrueNAS 25.10 server — zero risk.';

  @override
  String get tofuTitle => 'Trust This NAS Certificate?';

  @override
  String get tofuMismatchTitle => 'Warning: NAS Certificate Changed!';

  @override
  String get tofuBody =>
      'TrueNAS uses a self-signed certificate by default. Confirm that this server belongs to your network before saving its fingerprint.';

  @override
  String tofuMismatchBody(String host) {
    return 'The certificate fingerprint for $host no longer matches what you trusted earlier. Only continue if you intentionally renewed or reinstalled TrueNAS.';
  }

  @override
  String get tofuFingerprintLabel => 'SHA-256 Fingerprint';

  @override
  String get tofuHostLabel => 'Server';

  @override
  String get tofuTrustAndContinue => 'Trust & Connect';

  @override
  String get tofuCancel => 'Cancel';

  @override
  String get connBadgeLan => 'Local LAN';

  @override
  String get connBadgeRemote => 'Encrypted Remote';

  @override
  String get connBadgeDemo => 'Demo Sandbox';

  @override
  String get connBadgeOffline => 'Reconnecting...';

  @override
  String get healthAllGoodTitle => 'Everything Looks Healthy';

  @override
  String get healthAllGoodSubtitle =>
      'All storage pools and drives are operating normally.';

  @override
  String get healthAttentionTitle => 'Needs Your Attention';

  @override
  String healthAttentionSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count warnings require review.',
      one: '1 warning requires review.',
    );
    return '$_temp0';
  }

  @override
  String get healthCriticalTitle => 'Action Required Immediately';

  @override
  String get healthCriticalSubtitle =>
      'One or more pools or drives have critical issues. Inspect below before unplugging any drive.';

  @override
  String get dashboardSystemCardTitle => 'System Pulse';

  @override
  String get dashboardUptimeLabel => 'Uptime';

  @override
  String get dashboardMemoryLabel => 'Memory';

  @override
  String get dashboardVersionLabel => 'TrueNAS Version';

  @override
  String get dashboardAdapterLabel => 'Protocol Adapter';

  @override
  String get dashboardPoolsTitle => 'Storage Pools';

  @override
  String get dashboardNoPoolsTitle => 'No Storage Pool Yet';

  @override
  String dashboardNoPoolsBody(int count) {
    return 'Your TrueNAS has $count unused drive(s) ready. Use PoolDeck\'s guided wizard or native TrueNAS to create your first protected storage pool.';
  }

  @override
  String get dashboardDrivesTitle => 'Drives & Temperatures';

  @override
  String get dashboardAlertsTitle => 'Health Alerts';

  @override
  String get dashboardNoAlerts =>
      'No active alerts. Your NAS is quiet and happy.';

  @override
  String get dashboardUpdateAvailableTitle =>
      'Official TrueNAS Update Available';

  @override
  String dashboardUpdateAvailableBody(String version) {
    return 'Version $version is ready from official iXsystems servers. PoolDeck never modifies your OS, so official updates stay safe.';
  }

  @override
  String get dashboardPreviewUpdateAction => 'Preview & Update';

  @override
  String get dashboardRefresh => 'Refresh';

  @override
  String get dashboardOpenNativeUi => 'Open Native TrueNAS UI';

  @override
  String get dashboardDisconnect => 'Switch / Disconnect NAS';

  @override
  String get poolStatusHealthy => 'Healthy';

  @override
  String get poolStatusDegraded => 'Protected (1+ Drive Issue)';

  @override
  String get poolStatusFaulted => 'Offline / Faulted';

  @override
  String get poolStatusUnknown => 'Unknown';

  @override
  String poolUsedOfTotal(String used, String total) {
    return '$used used of $total';
  }

  @override
  String get poolTermHint => 'Underlying: ZFS Storage Pool';

  @override
  String get driveTempUnknown => 'N/A';

  @override
  String get driveStatusHealthy => 'Healthy';

  @override
  String get driveStatusHot => 'Warm';

  @override
  String get driveStatusUnused => 'Ready to Use';

  @override
  String get guardrailManagedLabel => 'PoolDeck Managed';

  @override
  String get guardrailEditableLabel => 'Standard Editable';

  @override
  String get guardrailReadOnlyLabel => 'Read-Only Protected';

  @override
  String get guardrailReadOnlyTooltip =>
      'Complex native configuration detected. PoolDeck protects it in read-only mode to avoid overwriting advanced rules.';

  @override
  String get dryRunTitle => 'Preview Underlying TrueNAS Actions';

  @override
  String get dryRunSubtitle =>
      'Transparency first: inspect the exact JSON-RPC calls PoolDeck will send before anything changes.';

  @override
  String dryRunStepCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count TrueNAS actions',
      one: '1 TrueNAS action',
    );
    return '$_temp0';
  }

  @override
  String get dryRunConfirm => 'Run Now';

  @override
  String get dryRunCancel => 'Cancel';

  @override
  String get transparencyToggleLabel => 'Pro Mode';

  @override
  String get transparencyToggleHint =>
      'Reveal full TrueNAS admin consoles, ZFS/network/automation tools, and technical internals.';

  @override
  String get milestoneComingSoonTitle => 'Coming in Next Milestone';

  @override
  String get spacesPreviewSubtitle =>
      'M2 delivers the 4-in-1 Shared Space wizard (Dataset + Family Permissions + SMB + 1-Click Desktop Mount) and Read-Only Guardrails.';

  @override
  String get appsPreviewSubtitle =>
      'M4 delivers 1-click Tailscale remote networking and audited Immich / Jellyfin / FileBrowser orchestration.';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsSecurity => 'Security & Connection';

  @override
  String get settingsBiometricLock => 'Biometric App Lock';

  @override
  String get settingsSavedServers => 'Saved NAS Profiles';

  @override
  String get settingsAbout => 'About PoolDeck';

  @override
  String get settingsAboutBody =>
      'Apache-2.0 open-source local-first client for TrueNAS 25.04+. Zero cloud lock-in.';

  @override
  String get alertDismiss => 'Dismiss';

  @override
  String get actionOpenNative => 'Open in Native WebUI';

  @override
  String errorConnectionFailed(String details) {
    return 'Could not reach TrueNAS: $details';
  }

  @override
  String errorUnsupportedVersion(String version) {
    return 'TrueNAS $version is older than 25.04. PoolDeck requires TrueNAS 25.04+ (JSON-RPC 2.0 WebSocket API).';
  }

  @override
  String get errorInvalidCredentials =>
      'Login failed. Check your username/password or API key.';

  @override
  String get poolCreateAction => 'Create Storage Pool';

  @override
  String get poolWizardTitle => 'Guided Storage Pool Wizard';

  @override
  String get poolWizardNameLabel => 'Pool Name';

  @override
  String get poolWizardNameHint => 'e.g. tank or family-data';

  @override
  String get poolWizardSelectDrives => 'Select Unused Drives';

  @override
  String get poolWizardProtectionTitle => 'Protection Level';

  @override
  String get poolProfileMirrorTitle =>
      'Two-Way Mirror (1+ drive fault tolerance)';

  @override
  String get poolProfileMirrorDesc =>
      'Best for 2 drives. Easy to expand later; half capacity used for safety.';

  @override
  String get poolProfileRaidz1Title => 'Balanced Protection (1 drive can fail)';

  @override
  String get poolProfileRaidz1Desc =>
      'Best for 3–5 drives. Great balance of usable space and safety.';

  @override
  String get poolProfileRaidz2Title => 'Double Protection (2 drives can fail)';

  @override
  String get poolProfileRaidz2Desc =>
      'Recommended for 4+ large drives. Survives two simultaneous failures.';

  @override
  String get poolProfileStripeTitle => 'Zero Redundancy (Danger: Stripe)';

  @override
  String get poolProfileStripeDesc =>
      'Maximum capacity with NO protection. Losing any drive loses all data.';

  @override
  String get poolShowDangerOptions =>
      'Show advanced risky layouts (No Redundancy)';

  @override
  String poolMixedDriveWarning(String wasted, String smallest) {
    return 'Mixed drive sizes detected: $wasted cannot be used because ZFS matches the smallest drive ($smallest).';
  }

  @override
  String poolUsableCapacity(String usable) {
    return 'Usable Space: $usable';
  }

  @override
  String poolRedundancyCapacity(String overhead) {
    return 'Protection Overhead: $overhead';
  }

  @override
  String get poolPreviewAndCreate => 'Preview & Create Pool';

  @override
  String get spaceCreateAction => 'New Shared Space';

  @override
  String get spaceWizardTitle => 'Create Shared Space (4-in-1)';

  @override
  String get spacePoolLabel => 'Storage Pool';

  @override
  String get spaceNameLabel => 'Folder / Share Name';

  @override
  String get spaceNameHint => 'e.g. FamilyPhotos or Movies';

  @override
  String get spaceDescLabel => 'Short Note (Optional)';

  @override
  String get spaceDailySnapshotsToggle => 'Enable Daily Time-Machine Snapshots';

  @override
  String get spaceDailySnapshotsHint =>
      'Automatically keep 14 days of snapshots to undo accidental deletions.';

  @override
  String get spacePreviewAndCreate => 'Preview & Create Space';

  @override
  String get familyMembersTitle => 'Family Permissions';

  @override
  String get familyAddMemberAction => 'Add Family Member';

  @override
  String get familyAddMemberTitle => 'Add Family SMB Account';

  @override
  String get familyUsernameLabel => 'Login Username';

  @override
  String get familyFullNameLabel => 'Display Name';

  @override
  String get familyPasswordLabel => 'Password';

  @override
  String get familyNoMembersHint =>
      'No family members added yet. Add a member to grant folder access.';

  @override
  String get accessHidden => 'Hidden';

  @override
  String get accessReadOnly => 'Read Only';

  @override
  String get accessReadWrite => 'Read & Write';

  @override
  String get spaceSavePermissions => 'Preview & Save Permissions';

  @override
  String get familyCardAction => 'Family Connection Card';

  @override
  String get familyCardTitle => 'Share With Family';

  @override
  String get familyCardCopyAction => 'Copy Instructions';

  @override
  String get familyCardCopied => 'Connection instructions copied to clipboard';

  @override
  String get mountSmbAction => 'Mount SMB Drive';

  @override
  String get editPermissionsAction => 'Edit Permissions';

  @override
  String get timeMachineAction => 'Time Machine';

  @override
  String timeMachineTitle(String space) {
    return 'Time Machine — $space';
  }

  @override
  String get timeMachinePolicyTitle => 'Automatic Protection Schedule';

  @override
  String get timeMachinePresetOff => 'Off';

  @override
  String get timeMachinePresetLight => '7-Day Daily';

  @override
  String get timeMachinePresetDaily14 => '14-Day Family';

  @override
  String get timeMachinePresetHourly => 'Hourly + 30d';

  @override
  String get timeMachinePresetCustom => 'Custom (TrueNAS WebUI)';

  @override
  String get timeMachineTakeNowAction => 'Take Snapshot Now';

  @override
  String get timeMachineLabelHint => 'Optional note (e.g. before-cleanup)';

  @override
  String timeMachineSnapshotsTitle(int count) {
    return 'Recovery Points ($count)';
  }

  @override
  String get timeMachineNoSnapshots =>
      'No snapshots yet. Take an instant snapshot or enable an automatic schedule above.';

  @override
  String get timeMachineSafeCloneAction => 'Safe Clone Recovery';

  @override
  String timeMachineSafeCloneSuccess(String dataset) {
    return 'Cloned to isolated folder \"$dataset\". Browse and copy back files safely.';
  }

  @override
  String get timeMachineRollbackAction => 'Rollback (Danger)';

  @override
  String timeMachineRollbackSuccess(String dataset) {
    return 'Rolled back \"$dataset\" to selected snapshot.';
  }

  @override
  String get timeMachineShareRecoveryToggle =>
      'Also share cloned recovery folder over SMB';

  @override
  String faultyDriveBannerTitle(String pool) {
    return 'Drive Attention Needed in \"$pool\"';
  }

  @override
  String faultyDriveBannerBody(String disk, String serial, String status) {
    return 'Drive $disk (S/N …$serial) is $status. Redundancy is degraded; replace soon to restore full protection.';
  }

  @override
  String get faultyDriveReplaceAction => 'Guided Drive Replacement';

  @override
  String get replaceWizardTitle => 'Guided Drive Replacement (4 Steps)';

  @override
  String get replaceStep1Title => '1. Identify the Exact Faulty Drive';

  @override
  String get replaceStep1Body =>
      'Before pulling any drive, check the barcode sticker on the tray and verify the last 6 digits of its Serial Number match below:';

  @override
  String get replaceSerialLast6Label => 'Serial Number (Last 6)';

  @override
  String get replaceStep2Title => '2. Safely Offline & Physical Swap';

  @override
  String replaceAlreadyOfflineHint(String status) {
    return 'TrueNAS already marks this drive as $status — no software offline step needed. Once the new drive is connected, continue to Step 3.';
  }

  @override
  String get replaceOfflineNowAction => 'Safely Offline Drive First';

  @override
  String get replaceStep3Title => '3. Choose a Replacement Drive';

  @override
  String replaceMinSizeHint(String minSize) {
    return 'Minimum required capacity: $minSize';
  }

  @override
  String replaceNoEligibleDrives(String minSize) {
    return 'No unused drives meet the minimum size ($minSize). Connect a spare drive and tap Refresh.';
  }

  @override
  String get replaceEligibleBadge => 'Compatible';

  @override
  String get replaceIneligibleBadge => 'Too Small';

  @override
  String get replaceStep4Title => '4. Preview & Rebuild Data (Resilver)';

  @override
  String get replaceStartAction => 'Preview & Start Rebuild';

  @override
  String replaceSuccessBanner(String pool) {
    return 'Drive replacement complete! Pool \"$pool\" is rebuilding or back to healthy.';
  }

  @override
  String get appsPoolUnconfiguredTitle => 'Set Up Docker Apps Engine';

  @override
  String get appsPoolUnconfiguredBody =>
      'Choose which storage pool will host TrueNAS Docker apps (creates a hidden system dataset \"ix-apps\").';

  @override
  String get appsPoolSelectLabel => 'Apps Storage Pool';

  @override
  String get appsPoolEnableAction => 'Initialize Apps Engine';

  @override
  String appsEngineRunningBadge(String pool) {
    return 'Apps Engine Ready ($pool)';
  }

  @override
  String get appsRemoteHeroTitle => 'Encrypted Remote Access Anywhere';

  @override
  String get appsRemoteHeroSubtitle =>
      'Reach your NAS securely outside home via Tailscale, ZeroTier, WireGuard, or your own domain with automatic LAN/Remote failover.';

  @override
  String appsRemoteConfiguredBadge(String host) {
    return 'Remote Endpoint: $host';
  }

  @override
  String get appsRemoteSetupAction => 'Configure Remote Access';

  @override
  String get appsRemoteManageAction => 'Edit Remote Endpoint';

  @override
  String appsInstalledSectionTitle(int count) {
    return 'Installed Apps ($count)';
  }

  @override
  String get appsInstalledEmpty =>
      'No Docker apps installed yet. Pick an audited app below to deploy in one click.';

  @override
  String get appsCuratedSectionTitle => 'Audited Custom Compose Apps';

  @override
  String get appsCuratedSubtitle =>
      'Version-pinned official Docker Compose templates — zero unstable third-party catalogs. Your photos and media stay safely in your ZFS Shared Spaces.';

  @override
  String get appsInstallAction => 'Install';

  @override
  String get appsInstalledBadge => 'Installed';

  @override
  String get appsStartAction => 'Start';

  @override
  String get appsStopAction => 'Stop';

  @override
  String get appsOpenWebUiAction => 'Open App';

  @override
  String get appsRemoveAction => 'Remove';

  @override
  String get appsDescTailscale =>
      'Zero-config encrypted P2P Mesh VPN (zero relay cost) to reach your NAS from anywhere.';

  @override
  String get appsDescImmich =>
      'Self-hosted family AI photo & video backup — an open-source Google Photos alternative.';

  @override
  String get appsDescJellyfin =>
      'Private home theater poster wall & hardware-accelerated streaming for all devices.';

  @override
  String get appsDescFilebrowser =>
      'Lightweight web file explorer to browse, upload, and manage NAS folders in any browser.';

  @override
  String appWizardTitle(String appName) {
    return 'Install $appName';
  }

  @override
  String get appWizardNameLabel => 'App Instance Name (lowercase)';

  @override
  String get appWizardFolderLabel => 'Shared Space Folder to Mount';

  @override
  String get appWizardNoSpacesHint =>
      'Create a Shared Space first so this app has a folder to store or read your files.';

  @override
  String get appWizardPortLabel => 'Web Access Port';

  @override
  String get appWizardHwTranscodeToggle =>
      'Enable Intel/AMD Hardware Transcoding (/dev/dri)';

  @override
  String get appWizardDeployAction => 'Preview Compose & Install';

  @override
  String get tailscaleWizardTitle => 'Zero-Relay Remote Access Wizard';

  @override
  String get tailscaleStep1Title =>
      '1. Deploy Tailscale on TrueNAS (skip if already installed)';

  @override
  String get tailscaleAuthKeyLabel => 'Tailscale Auth Key';

  @override
  String get tailscaleAuthKeyHint =>
      'tskey-auth-... (Tailscale Admin Console -> Settings -> Keys)';

  @override
  String get tailscaleHostnameLabel => 'NAS Hostname in Tailnet';

  @override
  String get tailscaleExitNodeToggle =>
      'Advertise as Exit Node (route travel traffic via home)';

  @override
  String get tailscaleDeployBtn => 'Preview & Deploy Tailscale';

  @override
  String get tailscaleStep2Title => '2. Bind Tailscale Address to PoolDeck';

  @override
  String get tailscaleRemoteHostLabel => 'Tailscale MagicDNS or 100.x IP';

  @override
  String get tailscaleRemoteHostHint =>
      'e.g. truenas.tail1234.ts.net or 100.88.42.10';

  @override
  String get tailscaleSaveRemoteBtn => 'Save Remote Endpoint';

  @override
  String tailscaleSavedNotice(String host) {
    return 'Remote endpoint saved! PoolDeck will automatically switch to $host when outside home Wi-Fi.';
  }

  @override
  String get loginAccessModeTitle => 'Access Mode';

  @override
  String get loginModeReadOnlyTitle => 'Read-Only Inspection (Zero Writes)';

  @override
  String get loginModeReadOnlyDesc =>
      'Recommended for TrueNAS veterans: blocks every write API at transport level and skips creating an API key.';

  @override
  String get loginModeFullAdminTitle => 'Full Management';

  @override
  String get loginModeFullAdminDesc =>
      'Enable pool, space, snapshot, disk swap, and app wizards (every write still shows an action preview confirmation).';

  @override
  String get readOnlyBadgeClient => 'Read-Only Safe Mode';

  @override
  String get readOnlyBadgeServer => 'TrueNAS Read-Only Role';

  @override
  String get readOnlyUnlockAction => 'Unlock Admin';

  @override
  String get readOnlyLockAction => 'Lock Read-Only';

  @override
  String get readOnlyUnlockDialogTitle => 'Switch to Full Management?';

  @override
  String get readOnlyUnlockDialogBody =>
      'You are currently in Read-Only Inspection Mode. Unlocking enables guided write operations (every write still requires action preview confirmation).';

  @override
  String get readOnlyBlockedTooltip => 'Disabled in Read-Only Mode';

  @override
  String get navConfigVault => 'Config Vault';

  @override
  String get configVaultTitle => 'Config Backup & Audit Vault';

  @override
  String get configVaultBackupCardTitle => 'Official TrueNAS Config Backup';

  @override
  String get configVaultBackupCardBody =>
      'Downloads the 100% official TrueNAS archive (via core.download + config.save) for disaster recovery without ever touching TrueNAS internal SQLite.';

  @override
  String get configVaultIncludeSecrets =>
      'Include password secret seed & pool encryption keys (recommended)';

  @override
  String get configVaultDownloadAction => 'Back Up Official Config';

  @override
  String configVaultBackupsListTitle(int count) {
    return 'Saved Official Backups ($count)';
  }

  @override
  String get configVaultNoBackups =>
      'No official config backups saved on this device yet. Back up before system upgrades or major changes.';

  @override
  String get configVaultAuditTitle => 'Declarative Config Audit & Diff';

  @override
  String get configVaultCaptureAction => 'Capture Audit Snapshot';

  @override
  String get configVaultTabTimeline => 'Timeline Diff';

  @override
  String get configVaultTabBaseline => 'Safety Baseline';

  @override
  String get configVaultNoChanges =>
      'No configuration changes detected since the previous audit snapshot.';

  @override
  String get configVaultNeedSnapshotHint =>
      'Capture at least 1 audit snapshot to track TrueNAS configuration changes over time.';

  @override
  String configVaultNotesTitle(int count) {
    return 'Local Plain-Language Notes ($count)';
  }

  @override
  String get configVaultAddNoteAction => 'Add / Edit Note';

  @override
  String get configVaultNoteHint =>
      'e.g. Family media library for living room TV — do not delete';

  @override
  String get configVaultFixSafelyAction => 'Open Guided View';

  @override
  String get navCloudServices => 'App Center';

  @override
  String get catAllInstalled => 'Installed';

  @override
  String get catRemoteAccess => 'Remote Home';

  @override
  String get catPhotoLibrary => 'Family Photos';

  @override
  String get catMediaCenter => 'Media & Downloads';

  @override
  String get catPeerBackup => 'Encrypted Friend Backup';

  @override
  String get catWebFiles => 'Files & Cloud';

  @override
  String appsDetectedExistingBadge(String source) {
    return 'Detected Existing ($source)';
  }

  @override
  String get appsDescZerotier =>
      'Flexible virtual LAN VPN supporting self-hosted Moon relays for complex home networks.';

  @override
  String get appsDescPhotoprism =>
      'AI photo gallery designed to index your existing organized folders read-only without moving files.';

  @override
  String get appsDescSyncthing =>
      'Zero-cost off-site 3-2-1 backup with a friend\'s NAS — client-side content encryption & filename obfuscation.';

  @override
  String get appWizardZeroTierNetLabel => 'ZeroTier 16-char Network ID';

  @override
  String get appWizardClientCardTitle => 'Official Client App Info';

  @override
  String get syncthingPairAction => 'Encrypted Friend Pairing';

  @override
  String get syncthingDialogTitle =>
      'Encrypted Friend Off-Site Vault (Syncthing)';

  @override
  String get syncthingMyDeviceIdLabel =>
      'This NAS Device ID (share with friend)';

  @override
  String get syncthingApiKeyLabel => 'Syncthing REST API Key';

  @override
  String get syncthingConnectBtn => 'Connect to Syncthing';

  @override
  String get syncthingRoleSender => 'Encrypt & send my folder to friend\'s NAS';

  @override
  String get syncthingRoleReceiver =>
      'Host encrypted vault for friend (Receive Encrypted)';

  @override
  String get syncthingPeerIdLabel => 'Friend\'s Syncthing Device ID';

  @override
  String get syncthingPeerNameLabel => 'Friend Nickname';

  @override
  String get syncthingFolderLabel => 'Backup Vault Folder Name';

  @override
  String get syncthingPassphraseLabel =>
      'Encryption Passphrase (encrypts contents & obfuscates filenames)';

  @override
  String get syncthingGenPassBtn => 'Generate Strong Key';

  @override
  String get syncthingPairSubmitBtn => 'Preview & Pair Encrypted Vault';

  @override
  String get syncthingPairSuccess =>
      'Encrypted peer vault configured! Your friend only stores obfuscated ciphertext blocks.';

  @override
  String get otpDialogTitle => 'Two-Factor Authentication (2FA)';

  @override
  String otpDialogBody(String username) {
    return 'Enter the 6-digit code from your authenticator app for \"$username\" to finish signing in.';
  }

  @override
  String get otpCodeLabel => '6-Digit Authenticator Code';

  @override
  String get otpSubmitAction => 'Verify & Sign In';

  @override
  String get otpUseApiKeyHint =>
      'Tip: You can also sign in directly with a TrueNAS API Key (Settings > My API Keys) to skip interactive 2FA.';

  @override
  String get configVaultServerRoDisabledHint =>
      'Disabled for TrueNAS Read-Only Role: TrueNAS restricts config.save archive exports to Full Admin accounts because backups can include encryption keys. Declarative audit snapshots and local notes remain fully available below.';

  @override
  String get opsStripTitle => 'System Protection & Virtualization';

  @override
  String opsUpsConfigured(String mode) {
    return 'UPS Protected ($mode)';
  }

  @override
  String opsReplicationStatus(int count) {
    return 'Replication: $count task(s)';
  }

  @override
  String opsCloudSyncStatus(int count) {
    return 'Cloud Sync: $count task(s)';
  }

  @override
  String opsVmsSummary(int running, int total) {
    return 'VMs: $running/$total running';
  }

  @override
  String opsVmErrorAlert(int count) {
    return '$count VM Error — Open WebUI';
  }

  @override
  String get storageZvolsTitle =>
      'Block Storage Volumes (ZVOLs for VMs / iSCSI)';

  @override
  String storageScrubScheduled(String schedule) {
    return 'Scrub: $schedule';
  }

  @override
  String get storageAutoTrimBadge => 'Auto-TRIM ON';

  @override
  String get spacesViewSharedFirst => 'Shared Spaces';

  @override
  String get spacesViewAllTree => 'All Datasets';

  @override
  String get spacesHiddenShareBadge => 'Hidden Share';

  @override
  String get spacesSubpathShareBadge => 'Subfolder Share';

  @override
  String get tmInheritedBannerTitle =>
      'Protected by Recursive Pool Snapshot Schedule';

  @override
  String tmInheritedBannerBody(int count, String summary) {
    return 'Covered by $count inherited parent/pool task(s): $summary';
  }

  @override
  String get catOpsAndSecurity => 'Ops & Proxy';

  @override
  String get appBindCustomUrlAction => 'Bind Custom URL';

  @override
  String appCustomUrlDialogTitle(String appName) {
    return 'Custom Web URL for $appName';
  }

  @override
  String get appCustomUrlInputHint =>
      'e.g. https://photos.home.arpa or http://192.168.1.50:2283 (leave blank to clear)';

  @override
  String appCustomUrlSavedNotice(String appName) {
    return 'Saved local access URL for $appName (stored locally in PoolDeck, zero NAS writes).';
  }

  @override
  String get appUpdateAvailableBadge => 'Image Update Available';

  @override
  String get sidebarCollapseTooltip => 'Collapse Sidebar';

  @override
  String get sidebarExpandTooltip => 'Expand Sidebar';

  @override
  String unusedBaysTitle(int count) {
    return 'Available Drive Bays ($count)';
  }

  @override
  String get unusedBaysSubtitle =>
      'Unassigned drives ready for a new storage pool or hot replacement.';

  @override
  String poolBaysSectionLabel(int count) {
    return 'Pool Drive Bays ($count)';
  }

  @override
  String get bayRoleData => 'Data';

  @override
  String get bayRoleCache => 'L2ARC';

  @override
  String get bayRoleLog => 'SLOG';

  @override
  String get bayRoleSpare => 'Spare';

  @override
  String get bayRoleSpecial => 'Special';

  @override
  String get onboardingPillZeroMod => 'Zero OS Changes';

  @override
  String get onboardingPillLocalFirst => '100% Local Direct';

  @override
  String get onboardingPillReadOnlySafe => 'Read-Only Safe';

  @override
  String get navSystemOps => 'System Ops';

  @override
  String get opsTabNotifications => 'Alerts & Mail';

  @override
  String get opsTabServices => 'Services';

  @override
  String get opsTabSecurity => '2FA & Security';

  @override
  String get opsTabGeneral => 'General & Keys';

  @override
  String get storageTabPools => 'Pools & Drives';

  @override
  String get storageTabProtection => 'Data Protection (3-2-1)';

  @override
  String get spacesTabSmb => 'SMB Shares';

  @override
  String get spacesTabTree => 'All Datasets';

  @override
  String get spacesTabNfs => 'NFS & Block';

  @override
  String get spacesTabAccounts => 'Users & Groups';

  @override
  String get appsTabVms => 'Virtual Machines';

  @override
  String get opsTabNetwork => 'Network';

  @override
  String get opsTabAutomation => 'Automation & Boot';
}

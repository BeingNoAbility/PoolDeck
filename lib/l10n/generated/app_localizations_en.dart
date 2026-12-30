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
  String get onboardingWelcomeTitle => 'Meet PoolDeck';

  @override
  String get onboardingWelcomeSubtitle =>
      'Manage your TrueNAS 25.10+ server directly on your network with clear guided workflows and official APIs.';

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
      'Used once at sign-in to create a dedicated device API key on TrueNAS; the password is not stored.';

  @override
  String get onboardingConnectButton => 'Connect to NAS';

  @override
  String get onboardingTryDemoButton => 'Try Built-in Demo NAS';

  @override
  String get onboardingDemoSubtitle =>
      'Explore PoolDeck immediately with a local simulated TrueNAS server — no hardware required.';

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
  String get dashboardAlertsTitle => 'Health Alerts';

  @override
  String get dashboardNoAlerts =>
      'No active alerts. Your NAS is quiet and happy.';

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
  String poolUsedOfTotal(String used, String total) {
    return '$used used of $total';
  }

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
      'Review the exact TrueNAS actions before applying changes.';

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
  String get settingsBiometricLock => 'Biometric App Lock';

  @override
  String get settingsSavedServers => 'Saved NAS Profiles';

  @override
  String get settingsAbout => 'About PoolDeck';

  @override
  String get settingsAboutBody =>
      'Open-source local client for TrueNAS under the Apache-2.0 license.';

  @override
  String get settingsPrivacyPolicy => 'Privacy Policy';

  @override
  String get settingsPrivacyPolicySubtitle =>
      'Local-first, zero tracking — view full policy';

  @override
  String get alertDismiss => 'Dismiss';

  @override
  String get actionOpenNative => 'Open in Native WebUI';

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
  String get timeMachineAction => 'Version History';

  @override
  String timeMachineTitle(String space) {
    return 'File Version History — $space';
  }

  @override
  String get timeMachinePolicyTitle => 'Automatic Protection Schedule';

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
  String appsRemoteConfiguredBadge(String host) {
    return 'Remote Endpoint: $host';
  }

  @override
  String get appsRemoteManageAction => 'Edit Remote Endpoint';

  @override
  String get appsInstalledEmpty =>
      'No Docker apps installed yet. Pick an audited app below to deploy in one click.';

  @override
  String get appsInstallAction => 'Install';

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
      'Encrypted peer-to-peer mesh VPN to reach your NAS from anywhere without port forwarding.';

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
  String get loginModeFullAdminTitle => 'Full Management';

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
  String get navConfigVault => 'Config Vault';

  @override
  String get configVaultBackupCardTitle => 'Official TrueNAS Config Backup';

  @override
  String get configVaultBackupCardBody =>
      'Downloads the official TrueNAS configuration archive via core.download for disaster recovery.';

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
  String get appsDescSyncthing =>
      'Off-site 3-2-1 peer backup with client-side content encryption and filename obfuscation.';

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
    return 'Saved local access URL for $appName on this device.';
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
  String get onboardingPillZeroMod => 'Official API';

  @override
  String get onboardingPillLocalFirst => 'Local Direct';

  @override
  String get onboardingPillReadOnlySafe => 'Read-Only Mode';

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
  String get spacesTabNfs => 'NFS & Block';

  @override
  String get spacesTabAccounts => 'Users & Groups';

  @override
  String get opsTabNetwork => 'Network';

  @override
  String get opsTabAutomation => 'Automation & Boot';

  @override
  String get opsPlanSaveSystemOutboundEmailSmtp =>
      'Save system outbound email (SMTP) settings';

  @override
  String opsPlanBindAlertRecipientEmailFor(Object p0) {
    return 'Bind alert recipient email for admin \"$p0\"';
  }

  @override
  String get opsPlanCreateEnableEmailAlertNotification =>
      'Create & enable Email alert notification service';

  @override
  String get opsPlanSaveEmailAlertNotificationSetup =>
      'Save Email & Alert Notification Setup';

  @override
  String get opsPlanUpdatesTruenasOutboundSmtpSettings =>
      'Updates TrueNAS outbound SMTP settings so disk and pool alerts reach your inbox.';

  @override
  String get opsPlanSendTestEmail => 'Send Test Email';

  @override
  String get opsPlanSendsATestEmailUsing =>
      'Sends a test email using the saved TrueNAS SMTP configuration.';

  @override
  String get opsPlanSendTestMessageViaMail => 'Send test message via mail.send';

  @override
  String opsPlanCreateAlertService(Object p0) {
    return 'Create Alert Service \"$p0\"';
  }

  @override
  String opsPlanUpdateAlertService(Object p0) {
    return 'Update Alert Service \"$p0\"';
  }

  @override
  String opsPlanConfiguresExternalTruenasAlertChannel(Object p0, Object p1) {
    return 'Configures external TrueNAS alert channel ($p0, min level $p1).';
  }

  @override
  String opsPlanDeleteAlertService(Object p0) {
    return 'Delete Alert Service \"$p0\"';
  }

  @override
  String get opsPlanTruenasWillStopSendingAlert =>
      'TrueNAS will stop sending alert notifications to this channel.';

  @override
  String opsPlanTestAlertService(Object p0) {
    return 'Test Alert Service \"$p0\"';
  }

  @override
  String get opsPlanSendsATestAlertTo =>
      'Sends a test alert to verify delivery through this channel.';

  @override
  String get opsPlanTriggerAlertserviceTest => 'Trigger alertservice.test';

  @override
  String get opsPlanUpdateAlertClassPolicies => 'Update Alert Class Policies';

  @override
  String opsPlanSavesCustomAlertLevelFrequency(Object p0) {
    return 'Saves custom alert level & frequency rules ($p0 rule(s)).';
  }

  @override
  String get opsPlanSaveAlertclassesUpdate => 'Save alertclasses.update';

  @override
  String opsPlanCreateScrubScheduleFor(Object p0) {
    return 'Create Scrub Schedule for \"$p0\"';
  }

  @override
  String opsPlanUpdateScrubScheduleFor(Object p0) {
    return 'Update Scrub Schedule for \"$p0\"';
  }

  @override
  String opsPlanSchedulesPeriodicZfsIntegrityVerificati(Object p0) {
    return 'Schedules periodic ZFS integrity verification (min threshold $p0 days).';
  }

  @override
  String get opsPlanCreatePeriodicScrubTask => 'Create periodic scrub task';

  @override
  String get opsPlanUpdatePeriodicScrubTask => 'Update periodic scrub task';

  @override
  String opsPlanDeleteScrubScheduleFor(Object p0) {
    return 'Delete Scrub Schedule for \"$p0\"';
  }

  @override
  String get opsPlanRemovesTheAutomaticScrubSchedule =>
      'Removes the automatic scrub schedule for this pool.';

  @override
  String get opsPlanDeleteScrubTask => 'Delete scrub task';

  @override
  String opsPlanSetsZfsPoolPropertyAutotrim(Object p0) {
    return 'Sets ZFS pool property autotrim=$p0 for background SSD block reclamation.';
  }

  @override
  String get opsPlanUpdatePoolAutotrimProperty =>
      'Update pool autotrim property';

  @override
  String opsPlanUpdateDrivePowerNotes(Object p0) {
    return 'Update Drive $p0 Power & Notes';
  }

  @override
  String opsPlanStandbyApm(Object p0, Object p1) {
    return 'Standby: $p0 • APM: $p1';
  }

  @override
  String get opsPlanUpdateDiskAttributes => 'Update disk attributes';

  @override
  String opsPlanUpdateDatasetProperties(Object p0) {
    return 'Update Dataset \"$p0\" Properties';
  }

  @override
  String get opsPlanUpdatesZfsDatasetQuotaCompression =>
      'Updates ZFS dataset quota, compression, recordsize, or comments online without data loss.';

  @override
  String get opsPlanUpdateZfsDatasetProperties =>
      'Update ZFS dataset properties';

  @override
  String opsPlanUnlockEncryptedDataset(Object p0) {
    return 'Unlock Encrypted Dataset \"$p0\"';
  }

  @override
  String get opsPlanUnlockMountEncryptedZfsDataset =>
      'Unlock & mount encrypted ZFS dataset';

  @override
  String opsPlanLockEncryptedDataset(Object p0) {
    return 'Lock Encrypted Dataset \"$p0\"';
  }

  @override
  String get opsPlanUnmountsTheDatasetAndUnloads =>
      'Unmounts the dataset and unloads its ZFS encryption key from RAM. Active shares or apps using it will stop.';

  @override
  String get opsPlanUnmountLockEncryptedDataset =>
      'Unmount & lock encrypted dataset';

  @override
  String opsPlanStartsTheDaemonImmediately(Object p0) {
    return 'Starts the $p0 daemon immediately.';
  }

  @override
  String opsPlanStopsImmediatelyActiveClientsWill(Object p0) {
    return 'Stops $p0 immediately; active clients will disconnect.';
  }

  @override
  String get opsPlanStartDaemon => 'Start daemon';

  @override
  String get opsPlanStopDaemon => 'Stop daemon';

  @override
  String opsPlanRestartService(Object p0) {
    return 'Restart Service \"$p0\"';
  }

  @override
  String opsPlanReloadsConfigurationAndRestarts(Object p0) {
    return 'Reloads configuration and restarts $p0.';
  }

  @override
  String get opsPlanRestartDaemon => 'Restart daemon';

  @override
  String get opsPlanSaveUpsPowerProtectionSettings =>
      'Save UPS Power Protection Settings';

  @override
  String get opsPlanConfiguresAutomatedCleanShutdownOn =>
      'Configures automated clean shutdown on power outage to protect ZFS integrity.';

  @override
  String get opsPlanUpdateUpsConfiguration => 'Update UPS configuration';

  @override
  String get opsPlanEnableUpsServiceAtBoot => 'Enable UPS service at boot';

  @override
  String get opsPlanStartUpsMonitoringService => 'Start UPS monitoring service';

  @override
  String get opsPlanSaveSshSecuritySettings => 'Save SSH Security Settings';

  @override
  String get opsPlanUpdateSshDaemonSettings => 'Update SSH daemon settings';

  @override
  String get opsPlanSaveGlobalSmbSettings => 'Save Global SMB Settings';

  @override
  String get opsPlanUpdatesGlobalSmbProtocolOptions =>
      'Updates global SMB protocol options (workgroup, Apple extensions, multichannel, and protocol floor).';

  @override
  String get opsPlanSecurityWarningSmb1HasKnown =>
      'Security warning: SMB1 has known critical vulnerabilities. Enable only for legacy hardware.';

  @override
  String get opsPlanCompatibilityNoticeRequiringSmb3Minimum =>
      'Compatibility notice: Requiring SMB3 minimum may prevent older media players or embedded devices from connecting.';

  @override
  String get opsPlanUpdateSmbGlobalConfig => 'Update SMB global config';

  @override
  String get opsPlanSaveGlobalNfsSettings => 'Save Global NFS Settings';

  @override
  String get opsPlanUpdatesNfsProtocolVersionsAnd =>
      'Updates NFS protocol versions and mount permissions.';

  @override
  String get opsPlanUpdateNfsGlobalConfig => 'Update NFS global config';

  @override
  String get opsPlanSaveFtpServiceSettings => 'Save FTP Service Settings';

  @override
  String get opsPlanUpdatesFtpPortConnectionLimits =>
      'Updates FTP port, connection limits, and TLS settings.';

  @override
  String get opsPlanUpdateFtpGlobalConfig => 'Update FTP global config';

  @override
  String opsPlanGenerate2faTotpSecretFor(Object p0) {
    return 'Generate 2FA TOTP Secret for \"$p0\"';
  }

  @override
  String get opsPlanGeneratesAFreshTotpSecret =>
      'Generates a fresh TOTP secret in TrueNAS and displays an offline QR code for your authenticator app.';

  @override
  String get opsPlanGenerateUser2faTotpSecret =>
      'Generate user 2FA TOTP secret';

  @override
  String opsPlanClear2faSecretFor(Object p0) {
    return 'Clear 2FA Secret for \"$p0\"';
  }

  @override
  String get opsPlanRemovesTheTotpSecretAssociated =>
      'Removes the TOTP secret associated with this user account.';

  @override
  String get opsPlanUnsetUser2faSecret => 'Unset user 2FA secret';

  @override
  String get opsPlanEnableGlobalTruenasTwoFactor =>
      'Enable Global TrueNAS Two-Factor Auth (2FA)';

  @override
  String get opsPlanDisableGlobalTruenasTwoFactor =>
      'Disable Global TrueNAS Two-Factor Auth (2FA)';

  @override
  String get opsPlanPasswordLoginsWillRequireA =>
      'Password logins will require a 6-digit TOTP code (API keys continue working).';

  @override
  String get opsPlanPasswordLoginsWillNoLonger =>
      'Password logins will no longer require a 2FA code.';

  @override
  String get opsPlanUpdateGlobal2faPolicy => 'Update global 2FA policy';

  @override
  String get opsPlanSaveTruenasSystemGeneralSettings =>
      'Save TrueNAS System General Settings';

  @override
  String get opsPlanUpdatesSystemTimezoneHttpsRedirect =>
      'Updates system timezone, HTTPS redirect, or WebUI ports.';

  @override
  String get opsPlanYouModifiedWebuiPortsRestarting =>
      'You modified WebUI ports. Restarting the WebUI will require reconnecting on the new port.';

  @override
  String get opsPlanUpdateSystemGeneralConfig => 'Update system general config';

  @override
  String opsPlanAddNtpServer(Object p0) {
    return 'Add NTP Server \"$p0\"';
  }

  @override
  String opsPlanUpdateNtpServer(Object p0) {
    return 'Update NTP Server \"$p0\"';
  }

  @override
  String get opsPlanKeepsTruenasSystemClockAccurate =>
      'Keeps TrueNAS system clock accurate for 2FA TOTP & TLS certificate validation.';

  @override
  String get opsPlanCreateNtpServer => 'Create NTP server';

  @override
  String opsPlanDeleteNtpServer(Object p0) {
    return 'Delete NTP Server \"$p0\"';
  }

  @override
  String get opsPlanRemovesThisNtpServerFrom =>
      'Removes this NTP server from TrueNAS time synchronization.';

  @override
  String opsPlanCreateApiKey(Object p0) {
    return 'Create API Key \"$p0\"';
  }

  @override
  String opsPlanIssuesANewTruenasApi(Object p0) {
    return 'Issues a new TrueNAS API Key for \"$p0\". The raw secret is shown only once.';
  }

  @override
  String get opsPlanIssueTruenasApiKey => 'Issue TrueNAS API Key';

  @override
  String opsPlanRevokeApiKey(Object p0) {
    return 'Revoke API Key \"$p0\"';
  }

  @override
  String get opsPlanImmediatelyRevokesAccessForAny =>
      'Immediately revokes access for any client or integration using this API key.';

  @override
  String get opsPlanRevokeDeleteApiKey => 'Revoke & delete API Key';

  @override
  String opsPlanGenerateImportSelfSignedTls(Object p0) {
    return 'Generate & Import Self-Signed TLS Cert \"$p0\"';
  }

  @override
  String opsPlanImportSelfSignedCert(Object p0) {
    return 'Import self-signed cert \"$p0\"';
  }

  @override
  String get opsPlanActivateForTruenasWebui => 'Activate for TrueNAS WebUI';

  @override
  String opsPlanSwitchWebuiCertificateTo(Object p0) {
    return 'Switch WebUI Certificate to \"$p0\"';
  }

  @override
  String opsPlanSetsAsTheActiveTruenas(Object p0) {
    return 'Sets \"$p0\" as the active TrueNAS WebUI HTTPS certificate.';
  }

  @override
  String get opsPlanUpdateActiveWebuiCertificate =>
      'Update active WebUI certificate';

  @override
  String opsPlanDeleteUnusedTlsCertificate(Object p0) {
    return 'Delete Unused TLS Certificate \"$p0\"';
  }

  @override
  String opsPlanPermanentlyDeletesUnusedCertificate(Object p0) {
    return 'Permanently deletes unused certificate \"$p0\".';
  }

  @override
  String opsPlanDeleteCertificate(Object p0) {
    return 'Delete certificate #$p0';
  }

  @override
  String opsPlanUpdateAcmeAuthenticator(Object p0) {
    return 'Update ACME Authenticator \"$p0\"';
  }

  @override
  String opsPlanAddAcmeAuthenticator(Object p0) {
    return 'Add ACME Authenticator \"$p0\"';
  }

  @override
  String get opsPlanConfiguresDns01AuthenticatorFor =>
      'Configures DNS-01 authenticator for automated Let\'s Encrypt renewals (tokens redacted).';

  @override
  String opsPlanUpdateAuthenticator(Object p0) {
    return 'Update authenticator #$p0';
  }

  @override
  String opsPlanCreateAuthenticator(Object p0) {
    return 'Create authenticator \"$p0\"';
  }

  @override
  String opsPlanDeleteAcmeAuthenticator(Object p0) {
    return 'Delete ACME Authenticator \"$p0\"';
  }

  @override
  String opsPlanRemovesDns01Authenticator(String p0) {
    return 'Removes DNS-01 authenticator \"$p0\". ACME certificates depending on it will no longer auto-renew.';
  }

  @override
  String opsPlanDeleteAuthenticator(Object p0) {
    return 'Delete authenticator #$p0';
  }

  @override
  String netPlanStageChangesFor(Object p0) {
    return 'Stage Changes for \"$p0\"';
  }

  @override
  String netPlanStageNewInterface(Object p0) {
    return 'Stage New Interface \"$p0\"';
  }

  @override
  String get netPlanStagesConfigurationChangesSafelyWithout =>
      'Stages configuration changes safely without dropping the network immediately. Click \"Test Changes (60s Auto-Rollback)\" next to apply safely.';

  @override
  String netPlanNoticeCarriesYourActivePooldeck(Object p0) {
    return 'Notice: \"$p0\" carries your active PoolDeck session. When tested, TrueNAS auto-rolls back after 60s if you lose connectivity.';
  }

  @override
  String netPlanStageUpdateFor(Object p0) {
    return 'Stage update for \"$p0\"';
  }

  @override
  String netPlanStageCreate(Object p0) {
    return 'Stage create \"$p0\"';
  }

  @override
  String netPlanVmBridgeWizardStaged(Object p0) {
    return 'VM Bridge \"$p0\" Wizard (Staged)';
  }

  @override
  String netPlanMigratesFromOntoNewBridge(String p0, String p1, String p2) {
    return 'Migrates $p0 from $p1 onto new bridge $p2 so VMs can reach the TrueNAS host. Staged first for safe 60s test commit.';
  }

  @override
  String get netPlanAfterStagingClickTestChanges =>
      'After staging, click \"Test Changes (60s Auto-Rollback)\" and then \"Keep Changes\" once verified.';

  @override
  String netPlanClearIpDhcpOn(Object p0) {
    return 'Clear IP/DHCP on $p0';
  }

  @override
  String netPlanCreateBridgeWithMember(Object p0, Object p1, Object p2) {
    return 'Create bridge $p0 ($p1) with member $p2';
  }

  @override
  String netPlanStageDeleteInterface(Object p0) {
    return 'Stage Delete Interface \"$p0\"';
  }

  @override
  String netPlanStagesRemovalOfInterfaceApplied(Object p0) {
    return 'Stages removal of interface \"$p0\" (applied after Test Commit).';
  }

  @override
  String netPlanDeleteInterface(Object p0) {
    return 'Delete interface $p0';
  }

  @override
  String netPlanTestNetworkChangesSAuto(Object p0) {
    return 'Test Network Changes (${p0}s Auto-Rollback)';
  }

  @override
  String netPlanAppliesStagedInterfaceChangesImmediatel(Object p0) {
    return 'Applies staged interface changes immediately. If connectivity drops, TrueNAS automatically rolls back after ${p0}s!';
  }

  @override
  String netPlanCommitWithSRollbackTimer(Object p0) {
    return 'Commit with ${p0}s rollback timer';
  }

  @override
  String get netPlanSaveGlobalNetworkSettings => 'Save Global Network Settings';

  @override
  String get netPlanUpdatesTruenasHostnameDnsNameservers =>
      'Updates TrueNAS hostname, DNS nameservers, and default gateways.';

  @override
  String get netPlanUpdateGlobalNetworkConfiguration =>
      'Update global network configuration';

  @override
  String get netPlanUpdateStaticRoute => 'Update Static Route';

  @override
  String get netPlanCreateStaticRoute => 'Create Static Route';

  @override
  String netPlanConfiguresStaticRouteForDestination(Object p0) {
    return 'Configures static route for destination $p0.';
  }

  @override
  String netPlanUpdateRoute(Object p0) {
    return 'Update route #$p0';
  }

  @override
  String netPlanCreateRoute(Object p0) {
    return 'Create route $p0';
  }

  @override
  String get netPlanDeleteStaticRoute => 'Delete Static Route';

  @override
  String netPlanRemovesStaticRouteToVia(Object p0, Object p1) {
    return 'Removes static route to $p0 via $p1.';
  }

  @override
  String netPlanDeleteRoute(Object p0) {
    return 'Delete route #$p0';
  }

  @override
  String get netPlanUpdateCronJob => 'Update Cron Job';

  @override
  String get netPlanCreateCronJob => 'Create Cron Job';

  @override
  String netPlanSavesScheduledCronJob(Object p0) {
    return 'Saves scheduled Cron job \"$p0\".';
  }

  @override
  String get netPlanRunCronJobNow => 'Run Cron Job Now';

  @override
  String netPlanImmediatelyRunsAs(Object p0, Object p1) {
    return 'Immediately runs as $p0: $p1';
  }

  @override
  String netPlanRunCronJob(Object p0) {
    return 'Run cron job #$p0';
  }

  @override
  String get netPlanDeleteCronJob => 'Delete Cron Job';

  @override
  String netPlanRemovesCronJob(Object p0) {
    return 'Removes Cron job \"$p0\".';
  }

  @override
  String get netPlanUpdateInitShutdownScript => 'Update Init/Shutdown Script';

  @override
  String get netPlanCreateInitShutdownScript => 'Create Init/Shutdown Script';

  @override
  String netPlanRunsAutomaticallyDuringTruenasPhase(Object p0) {
    return 'Runs automatically during TrueNAS $p0 phase.';
  }

  @override
  String netPlanUpdateInitScript(Object p0) {
    return 'Update init script #$p0';
  }

  @override
  String netPlanCreateInitScript(Object p0) {
    return 'Create init script ($p0)';
  }

  @override
  String get netPlanDeleteInitShutdownScript => 'Delete Init/Shutdown Script';

  @override
  String netPlanRemoves(Object p0, Object p1) {
    return 'Removes \"$p0\" ($p1).';
  }

  @override
  String netPlanDeleteInitScript(Object p0) {
    return 'Delete init script #$p0';
  }

  @override
  String netPlanActivateBootEnvironment(Object p0) {
    return 'Activate Boot Environment \"$p0\"';
  }

  @override
  String netPlanSetsAsActiveOnNext(Object p0) {
    return 'Sets \"$p0\" as active on next TrueNAS reboot.';
  }

  @override
  String netPlanActivateBootEnv(Object p0) {
    return 'Activate boot env $p0';
  }

  @override
  String netPlanKeepProtect(Object p0) {
    return 'Keep/Protect \"$p0\"';
  }

  @override
  String netPlanUnlock(Object p0) {
    return 'Unlock \"$p0\"';
  }

  @override
  String get netPlanPreventsAutomaticPruningOrAccidental =>
      'Prevents automatic pruning or accidental deletion.';

  @override
  String get netPlanRemovesKeepProtection => 'Removes keep protection.';

  @override
  String netPlanSetKeep(Object p0) {
    return 'Set keep=$p0';
  }

  @override
  String netPlanCloneBootEnvironment(Object p0) {
    return 'Clone Boot Environment -> $p0';
  }

  @override
  String netPlanClonesInto(Object p0, Object p1) {
    return 'Clones \"$p0\" into \"$p1\".';
  }

  @override
  String netPlanDestroyBootEnvironment(Object p0) {
    return 'Destroy Boot Environment \"$p0\"';
  }

  @override
  String netPlanPermanentlyDeletesInactiveBootEnvironme(Object p0) {
    return 'Permanently deletes inactive boot environment \"$p0\" to reclaim boot-pool space.';
  }

  @override
  String netPlanDestroyBootEnv(Object p0) {
    return 'Destroy boot env $p0';
  }

  @override
  String get netPlanScrubOsBootPool => 'Scrub OS Boot Pool';

  @override
  String get netPlanRunsAnOnlineZfsChecksum =>
      'Runs an online ZFS checksum scrub on the TrueNAS boot-pool.';

  @override
  String get netPlanStartBootPoolScrub => 'Start boot-pool scrub';

  @override
  String get nasPlanUploadRestoreTruenasConfiguration =>
      'Upload & Restore TrueNAS Configuration';

  @override
  String nasPlanUploadsKbToReplacingAll(Object p0, Object p1, Object p2) {
    return 'Uploads \"$p0\" ($p1 KB) to \"$p2\", replacing all TrueNAS system configuration and triggering an automatic reboot.';
  }

  @override
  String get nasPlanCriticalConfigRestoreOverwritesUsers =>
      'CRITICAL: Config restore overwrites users, shares, networking, services, and tasks, then reboots TrueNAS automatically.';

  @override
  String nasPlanUploadConfigArchiveViaTofu(Object p0) {
    return 'Upload config archive ($p0) via TOFU HTTPS';
  }

  @override
  String get protPlanUpdatePeriodicSnapshotTask =>
      'Update Periodic Snapshot Task';

  @override
  String get protPlanCreatePeriodicSnapshotTask =>
      'Create Periodic Snapshot Task';

  @override
  String protPlanConfiguresAutomaticZfsSnapshotRetentio(Object p0) {
    return 'Configures automatic ZFS snapshot retention and schedule for $p0.';
  }

  @override
  String protPlanUpdateSnapshotTask(Object p0) {
    return 'Update snapshot task #$p0';
  }

  @override
  String get protPlanCreateSnapshotTask => 'Create snapshot task';

  @override
  String get protPlanRunPeriodicSnapshotNow => 'Run Periodic Snapshot Now';

  @override
  String protPlanImmediatelyTriggersSnapshotTaskOn(Object p0, Object p1) {
    return 'Immediately triggers snapshot task #$p0 on $p1 (zero downtime).';
  }

  @override
  String protPlanTriggerSnapshotTask(Object p0) {
    return 'Trigger snapshot task #$p0';
  }

  @override
  String get protPlanDeletePeriodicSnapshotTask =>
      'Delete Periodic Snapshot Task';

  @override
  String protPlanStopsAutomatedSnapshotSchedulingFor(Object p0) {
    return 'Stops automated snapshot scheduling for $p0 (existing snapshots remain).';
  }

  @override
  String protPlanDeleteSnapshotTask(Object p0) {
    return 'Delete snapshot task #$p0';
  }

  @override
  String get protPlanUpdateCloudStorageCredential =>
      'Update Cloud Storage Credential';

  @override
  String get protPlanAddCloudStorageCredential =>
      'Add Cloud Storage Credential';

  @override
  String protPlanSavesCloudCredentialSecretKeys(Object p0) {
    return 'Saves cloud credential \"$p0\". Secret keys are redacted from previews and encrypted by TrueNAS.';
  }

  @override
  String protPlanUpdateCloudCredential(Object p0) {
    return 'Update cloud credential #$p0';
  }

  @override
  String protPlanCreateCloudCredential(Object p0) {
    return 'Create cloud credential \"$p0\"';
  }

  @override
  String get protPlanDeleteCloudCredential => 'Delete Cloud Credential';

  @override
  String protPlanRemovesCloudCredentialEnsureNo(Object p0) {
    return 'Removes cloud credential \"$p0\" (ensure no tasks reference it).';
  }

  @override
  String get protPlanUpdateCloudSyncTask => 'Update Cloud Sync Task';

  @override
  String get protPlanCreateCloudSyncTask => 'Create Cloud Sync Task';

  @override
  String protPlanConfiguresToSyncLocalFolders(Object p0) {
    return 'Configures \"$p0\" to sync local folders with off-site cloud storage.';
  }

  @override
  String protPlanUpdateCloudSync(Object p0) {
    return 'Update cloud sync #$p0';
  }

  @override
  String protPlanCreateCloudSync(Object p0) {
    return 'Create cloud sync \"$p0\"';
  }

  @override
  String get protPlanRunCloudSyncNow => 'Run Cloud Sync Now';

  @override
  String protPlanImmediatelyTriggers(Object p0, Object p1, Object p2) {
    return 'Immediately triggers \"$p0\" ($p1 / $p2).';
  }

  @override
  String protPlanStartCloudSync(Object p0) {
    return 'Start cloud sync #$p0';
  }

  @override
  String get protPlanAbortCloudSyncTask => 'Abort Cloud Sync Task';

  @override
  String protPlanSendsAnAbortRequestTo(Object p0) {
    return 'Sends an abort request to stop running task \"$p0\".';
  }

  @override
  String protPlanAbortCloudSync(Object p0) {
    return 'Abort cloud sync #$p0';
  }

  @override
  String get protPlanDeleteCloudSyncTask => 'Delete Cloud Sync Task';

  @override
  String protPlanDeletesCloudSyncTaskLocal(Object p0) {
    return 'Deletes cloud sync task \"$p0\" (local and cloud files remain intact).';
  }

  @override
  String protPlanDeleteCloudSync(Object p0) {
    return 'Delete cloud sync #$p0';
  }

  @override
  String get protPlanUpdateEncryptedCloudBackup =>
      'Update Encrypted Cloud Backup';

  @override
  String get protPlanCreateEncryptedCloudBackup =>
      'Create Encrypted Cloud Backup';

  @override
  String protPlanConfiguresDeduplicatedEncryptedResticS(Object p0) {
    return 'Configures deduplicated encrypted Restic snapshots for \"$p0\". Store the backup password safely offline.';
  }

  @override
  String protPlanUpdateCloudBackup(Object p0) {
    return 'Update cloud backup #$p0';
  }

  @override
  String protPlanCreateCloudBackup(Object p0) {
    return 'Create cloud backup \"$p0\"';
  }

  @override
  String get protPlanRunEncryptedCloudBackupNow =>
      'Run Encrypted Cloud Backup Now';

  @override
  String protPlanImmediatelyRunsEncryptedIncrementalBac(Object p0) {
    return 'Immediately runs encrypted incremental backup \"$p0\".';
  }

  @override
  String protPlanStartCloudBackup(Object p0) {
    return 'Start cloud backup #$p0';
  }

  @override
  String get protPlanAbortEncryptedCloudBackup =>
      'Abort Encrypted Cloud Backup';

  @override
  String protPlanAbortsRunningEncryptedCloudBackup(Object p0) {
    return 'Aborts running encrypted cloud backup \"$p0\".';
  }

  @override
  String protPlanAbortCloudBackup(Object p0) {
    return 'Abort cloud backup #$p0';
  }

  @override
  String get protPlanDeleteCloudBackupTask => 'Delete Cloud Backup Task';

  @override
  String protPlanDeletesTaskCloudResticRepository(Object p0) {
    return 'Deletes task \"$p0\" (cloud Restic repository data remains intact).';
  }

  @override
  String protPlanDeleteCloudBackup(Object p0) {
    return 'Delete cloud backup #$p0';
  }

  @override
  String get protPlanUpdateSshKeychainCredential =>
      'Update SSH Keychain Credential';

  @override
  String get protPlanCreateSshKeychainCredential =>
      'Create SSH Keychain Credential';

  @override
  String protPlanSavesForZfsReplicationAnd(Object p0) {
    return 'Saves \"$p0\" for ZFS Replication and Rsync SSH transport (private keys are redacted).';
  }

  @override
  String protPlanUpdateKeychain(Object p0) {
    return 'Update keychain #$p0';
  }

  @override
  String protPlanCreateKeychain(Object p0) {
    return 'Create keychain \"$p0\"';
  }

  @override
  String get protPlanDeleteSshKeychainCredential =>
      'Delete SSH Keychain Credential';

  @override
  String protPlanRemovesEnsureNoReplicationOr(Object p0) {
    return 'Removes \"$p0\" (ensure no replication or rsync tasks depend on it).';
  }

  @override
  String protPlanDeleteKeychainCredential(Object p0) {
    return 'Delete keychain credential #$p0';
  }

  @override
  String get protPlanUpdateZfsReplicationTask => 'Update ZFS Replication Task';

  @override
  String get protPlanCreateZfsReplicationTask => 'Create ZFS Replication Task';

  @override
  String protPlanConfiguresForIncrementalZfsSnapshot(Object p0) {
    return 'Configures \"$p0\" for incremental ZFS snapshot replication (local pool-to-pool or remote SSH).';
  }

  @override
  String protPlanUpdateReplication(Object p0) {
    return 'Update replication #$p0';
  }

  @override
  String protPlanCreateReplication(Object p0) {
    return 'Create replication \"$p0\"';
  }

  @override
  String get protPlanRunZfsReplicationNow => 'Run ZFS Replication Now';

  @override
  String protPlanImmediatelyRunsReplicatingSnapshotsTo(Object p0, Object p1) {
    return 'Immediately runs \"$p0\" replicating snapshots to $p1.';
  }

  @override
  String protPlanRunReplication(Object p0) {
    return 'Run replication #$p0';
  }

  @override
  String get protPlanDeleteZfsReplicationTask => 'Delete ZFS Replication Task';

  @override
  String protPlanDeletesReplicationTaskSourceAnd(Object p0) {
    return 'Deletes replication task \"$p0\" (source and target datasets remain untouched).';
  }

  @override
  String protPlanDeleteReplication(Object p0) {
    return 'Delete replication #$p0';
  }

  @override
  String get protPlanUpdateRsyncTask => 'Update Rsync Task';

  @override
  String get protPlanCreateRsyncTask => 'Create Rsync Task';

  @override
  String protPlanConfiguresFileLevelIncrementalRsync(Object p0) {
    return 'Configures file-level incremental Rsync task \"$p0\".';
  }

  @override
  String get protPlanRunRsyncTaskNow => 'Run Rsync Task Now';

  @override
  String protPlanImmediatelyRunsRsyncTask(Object p0) {
    return 'Immediately runs Rsync task \"$p0\".';
  }

  @override
  String protPlanRunRsyncTask(Object p0) {
    return 'Run rsync task #$p0';
  }

  @override
  String get protPlanDeleteRsyncTask => 'Delete Rsync Task';

  @override
  String protPlanDeletesRsyncTaskSyncedFiles(Object p0) {
    return 'Deletes Rsync task \"$p0\" (synced files are kept).';
  }

  @override
  String sharePlanUpdateSmbShare(Object p0) {
    return 'Update SMB Share \"$p0\"';
  }

  @override
  String get sharePlanUpdatesSmbShareStatusPurpose =>
      'Updates SMB share status, purpose preset, guest access, and browsing options.';

  @override
  String get sharePlanUpdateSmbShareAcl => 'Update SMB Share ACL';

  @override
  String sharePlanUpdatesShareLevelSmbAcl(Object p0) {
    return 'Updates Share-level SMB ACL for \"$p0\" without altering underlying filesystem ACLs.';
  }

  @override
  String sharePlanSaveShareAcl(Object p0) {
    return 'Save \"$p0\" Share ACL';
  }

  @override
  String get sharePlanUpdateNfsShareExport => 'Update NFS Share Export';

  @override
  String get sharePlanCreateNfsShareExport => 'Create NFS Share Export';

  @override
  String sharePlanConfiguresNfsExportAndClient(Object p0) {
    return 'Configures NFS export and client allowlist for $p0.';
  }

  @override
  String get sharePlanNoAuthorizedNetworksOrHosts =>
      'No authorized networks or hosts configured — any host on the network can mount this NFS share! Restricting to a LAN CIDR is strongly recommended.';

  @override
  String sharePlanUpdateNfsShare(Object p0) {
    return 'Update NFS share #$p0';
  }

  @override
  String sharePlanCreateNfsShare(Object p0) {
    return 'Create NFS share $p0';
  }

  @override
  String get sharePlanDeleteNfsShare => 'Delete NFS Share';

  @override
  String sharePlanStopsExportingUnderlyingDatasetAnd(Object p0) {
    return 'Stops exporting $p0 (underlying dataset and files remain intact).';
  }

  @override
  String sharePlanDeleteNfsExport(Object p0) {
    return 'Delete NFS export #$p0';
  }

  @override
  String sharePlanUpdateUser(Object p0) {
    return 'Update User \"$p0\"';
  }

  @override
  String sharePlanUpdateGroup(Object p0) {
    return 'Update Group \"$p0\"';
  }

  @override
  String sharePlanCreateGroup(Object p0) {
    return 'Create Group \"$p0\"';
  }

  @override
  String get sharePlanConfiguresGroupGidSmbSupport =>
      'Configures group GID, SMB support, and member assignments.';

  @override
  String sharePlanDeleteGroup(Object p0) {
    return 'Delete Group \"$p0\"';
  }

  @override
  String sharePlanDeletesLocalGroupGidMember(Object p0, Object p1) {
    return 'Deletes local group \"$p0\" (GID $p1); member user accounts remain.';
  }

  @override
  String sharePlanImportExistingPool(Object p0) {
    return 'Import Existing Pool \"$p0\"';
  }

  @override
  String sharePlanImportsExistingZfsPoolGuid(Object p0, Object p1) {
    return 'Imports existing ZFS pool \"$p0\" (GUID: $p1) online without erasing data.';
  }

  @override
  String sharePlanImportPool(Object p0) {
    return 'Import pool \"$p0\"';
  }

  @override
  String sharePlanExpandPool(Object p0) {
    return 'Expand Pool \"$p0\"';
  }

  @override
  String sharePlanExpandsZfsPoolOnlineTo(String p0) {
    return 'Expands ZFS pool \"$p0\" online to claim full capacity after upgrading member drives.';
  }

  @override
  String sharePlanAttachMirrorDiskTo(Object p0) {
    return 'Attach Mirror Disk to \"$p0\"';
  }

  @override
  String sharePlanAttachesUnusedDriveToVdev(
    String p0,
    String p1,
    String p2,
    String p3,
  ) {
    return 'Attaches unused drive $p0 ($p1) to $p2 vdev ($p3) for mirror redundancy.';
  }

  @override
  String sharePlanDestructiveWarningAllExistingData(Object p0) {
    return 'Destructive warning: all existing data on $p0 will be permanently erased during resilver.';
  }

  @override
  String sharePlanAttachToVdev(Object p0, Object p1) {
    return 'Attach $p0 to vdev $p1';
  }

  @override
  String sharePlanUpgradeZfsFeatureFlagsOn(Object p0) {
    return 'Upgrade ZFS Feature Flags on \"$p0\"';
  }

  @override
  String get sharePlanEnablesTheLatestOpenzfsFeature =>
      'Enables the latest OpenZFS feature flags supported by this TrueNAS release.';

  @override
  String get sharePlanIrreversibleOneWayOperationAfter =>
      'Irreversible one-way operation: after upgrading, older TrueNAS / OpenZFS versions will NOT be able to import this pool!';

  @override
  String sharePlanUpgradeZfsFlagsOn(Object p0) {
    return 'Upgrade ZFS flags on \"$p0\"';
  }

  @override
  String sharePlanDestroyExportPool(Object p0) {
    return 'Destroy & Export Pool \"$p0\"';
  }

  @override
  String sharePlanExportDisconnectPool(Object p0) {
    return 'Export / Disconnect Pool \"$p0\"';
  }

  @override
  String sharePlanWarningPermanentlyWipesAllData(Object p0) {
    return 'WARNING: Permanently wipes all data on \"$p0\" and disconnects it!';
  }

  @override
  String sharePlanSafelyUnmountsWhilePreservingOn(Object p0) {
    return 'Safely unmounts \"$p0\" while preserving on-disk data for later import.';
  }

  @override
  String get sharePlanCriticalDestroyTrueIsChecked =>
      'CRITICAL: destroy=true is checked — all datasets, snapshots, and files will be permanently destroyed!';

  @override
  String get sharePlanOnDiskDataIsPreserved =>
      'On-disk data is preserved (destroy=false), though shares/apps on this pool will stop until re-imported.';

  @override
  String sharePlanExportPool(Object p0) {
    return 'Export pool \"$p0\"';
  }

  @override
  String get sharePlanUpdateGlobalWebshareSettings =>
      'Update Global WebShare Settings';

  @override
  String get sharePlanUpdatesWebshareSearchIndexingPasskey =>
      'Updates WebShare search indexing, Passkey policy, and AI MCP server access.';

  @override
  String get sharePlanSecurityNoticeAiMcpWrite =>
      'Security notice: AI MCP write access enabled — assistants can create new files/folders (existing files cannot be overwritten/deleted).';

  @override
  String get sharePlanUpdateWebshareServiceConfig =>
      'Update WebShare service config';

  @override
  String sharePlanUpdateWebshare(Object p0) {
    return 'Update WebShare \"$p0\"';
  }

  @override
  String sharePlanCreateWebshare(Object p0) {
    return 'Create WebShare \"$p0\"';
  }

  @override
  String sharePlanPublishesOverTruenas270(Object p0) {
    return 'Publishes $p0 over TrueNAS 27.0 WebShare for browser access and TrueSearch indexing.';
  }

  @override
  String get sharePlanUpdateWebshareShare => 'Update WebShare share';

  @override
  String get sharePlanCreateWebshareShare => 'Create WebShare share';

  @override
  String sharePlanDeleteWebshare(Object p0) {
    return 'Delete WebShare \"$p0\"';
  }

  @override
  String sharePlanRemovesWebsharePublicationForAnd(Object p0) {
    return 'Removes WebShare publication for $p0 and disconnects active browser clients (underlying ZFS files stay intact).';
  }

  @override
  String get sharePlanDeleteWebshareEntry => 'Delete WebShare entry';

  @override
  String get sharePlanUpdateNativeS3ServiceConfig =>
      'Update Native S3 Service Config';

  @override
  String get sharePlanUpdatesTruenas270Native =>
      'Updates TrueNAS 27.0 native S3 listeners, TLS, region, and managed root dataset.';

  @override
  String get sharePlanNoticeChangingListenersReactorThreads =>
      'Notice: Changing listeners, reactor threads, or region will restart the S3 service.';

  @override
  String get sharePlanUpdateS3GlobalConfig => 'Update S3 global config';

  @override
  String sharePlanUpdateS3Bucket(Object p0) {
    return 'Update S3 Bucket \"$p0\"';
  }

  @override
  String sharePlanCreateS3Bucket(Object p0) {
    return 'Create S3 Bucket \"$p0\"';
  }

  @override
  String get sharePlanUpdatesS3BucketEnabledState =>
      'Updates S3 bucket enabled state and ownership.';

  @override
  String sharePlanExposesExistingDatasetAsA(Object p0) {
    return 'Exposes existing dataset $p0 as a read-only S3 bucket (DATASET layout) without modifying SMB/NFS files.';
  }

  @override
  String sharePlanCreatesANativeReadWrite(Object p0) {
    return 'Creates a native read-write ZFS-backed S3 bucket \"$p0\" inheriting ZFS snapshots & quotas.';
  }

  @override
  String sharePlanDeregisterS3Bucket(Object p0) {
    return 'Deregister S3 Bucket \"$p0\"';
  }

  @override
  String sharePlanStopsServingS3BucketIts(Object p0, Object p1) {
    return 'Stops serving S3 bucket \"$p0\". Its underlying ZFS dataset ($p1) and objects remain safely intact on disk.';
  }

  @override
  String sharePlanCreateS3AccessKey(Object p0) {
    return 'Create S3 Access Key \"$p0\"';
  }

  @override
  String sharePlanIssuesASigv4S3Credential(Object p0) {
    return 'Issues a SigV4 S3 credential pair bound to $p0 (cannot log into TrueNAS admin API). Secret is revealed once only.';
  }

  @override
  String get sharePlanIssueS3Sigv4AccessKey => 'Issue S3 SigV4 access key';

  @override
  String sharePlanDeleteS3AccessKey(Object p0) {
    return 'Delete S3 Access Key \"$p0\"';
  }

  @override
  String sharePlanRevokesKeyBackupClientsSigning(Object p0) {
    return 'Revokes key $p0; backup clients signing requests with it will immediately lose S3 access.';
  }

  @override
  String vmPlanImmediatelyCutsPowerToUnsaved(String p0) {
    return 'Immediately cuts power to \"$p0\" — unsaved guest data may be lost.';
  }

  @override
  String vmPlanSendsCommandTo(Object p0, Object p1) {
    return 'Sends $p0 command to \"$p1\".';
  }

  @override
  String get vmPlanWarningPreferGracefulShutdownAcpi =>
      'Warning: Prefer Graceful Shutdown (ACPI); use Force Power Off only when the guest is hung.';

  @override
  String vmPlanUpdateVm(Object p0) {
    return 'Update VM \"$p0\"';
  }

  @override
  String vmPlanCreateVm(Object p0) {
    return 'Create VM \"$p0\"';
  }

  @override
  String vmPlanAttachVirtualDevice(Object p0) {
    return 'Attach virtual device ($p0)';
  }

  @override
  String vmPlanCloneVm(Object p0) {
    return 'Clone VM \"$p0\"';
  }

  @override
  String vmPlanClonesIntoNewVm(String p0, String p1) {
    return 'Clones \"$p0\" into new VM \"$p1\".';
  }

  @override
  String vmPlanDeleteVm(Object p0) {
    return 'Delete VM \"$p0\"';
  }

  @override
  String vmPlanDangerDeletesAndPermanentlyDestroys(Object p0) {
    return 'DANGER: Deletes \"$p0\" AND permanently destroys attached ZVOL disks!';
  }

  @override
  String vmPlanDeletesVmDefinitionSafeDefault(Object p0) {
    return 'Deletes VM definition \"$p0\" (safe default: attached ZVOL disks are kept).';
  }

  @override
  String get vmPlanZvolsTrueIsEnabledAll =>
      'zvols=true is enabled: all data on attached ZVOL disks will be permanently erased!';

  @override
  String vmPlanUpdateVmDevice(Object p0) {
    return 'Update VM Device ($p0)';
  }

  @override
  String vmPlanAddVmDevice(Object p0) {
    return 'Add VM Device ($p0)';
  }

  @override
  String get vmPlanConfiguresVmVirtualHardwareTakes =>
      'Configures VM virtual hardware (takes effect on next VM boot).';

  @override
  String vmPlanUpdateDevice(Object p0) {
    return 'Update device #$p0';
  }

  @override
  String vmPlanCreateDevice(Object p0) {
    return 'Create $p0 device';
  }

  @override
  String vmPlanRemoveVmDevice(Object p0) {
    return 'Remove VM Device ($p0)';
  }

  @override
  String vmPlanDetachesFromTheVmUnderlying(Object p0) {
    return 'Detaches $p0 from the VM (underlying ZVOL data stays intact).';
  }

  @override
  String vmPlanDeleteDevice(Object p0) {
    return 'Delete device #$p0';
  }

  @override
  String vmPlanStartLxcContainer(Object p0) {
    return 'Start LXC Container \"$p0\"';
  }

  @override
  String vmPlanStartsLxcSystemContainerRoot(Object p0, Object p1) {
    return 'Starts LXC system container \"$p0\" (root dataset: $p1).';
  }

  @override
  String vmPlanStartContainer(Object p0) {
    return 'Start container #$p0';
  }

  @override
  String vmPlanForceKillContainer(Object p0) {
    return 'Force Kill Container \"$p0\"';
  }

  @override
  String vmPlanGracefullyStopContainer(Object p0) {
    return 'Gracefully Stop Container \"$p0\"';
  }

  @override
  String get vmPlanImmediatelyKillsContainerProcessesUnsave =>
      'Immediately kills container processes; unsaved guest writes may be lost.';

  @override
  String vmPlanSendsCleanShutdownSignalFalls(String p0) {
    return 'Sends clean shutdown signal (falls back to force after ${p0}s).';
  }

  @override
  String get vmPlanCautionForceKillTerminatesImmediately =>
      'Caution: Force kill terminates immediately; use only when unresponsive.';

  @override
  String vmPlanUpdateLxcContainer(Object p0) {
    return 'Update LXC Container \"$p0\"';
  }

  @override
  String get vmPlanUpdatesDescriptionMemoryCapCpu =>
      'Updates description, memory cap, CPU pinning, autostart, and shutdown timeout (resource caps apply on next start).';

  @override
  String get vmPlanUpdateContainerParameters => 'Update container parameters';

  @override
  String vmPlanDeleteLxcContainer(Object p0) {
    return 'Delete LXC Container \"$p0\"';
  }

  @override
  String get vmPlanWarningPermanentlyDestroysTheContainer =>
      'WARNING: Permanently destroys the container AND all child datasets, snapshots, and clones!';

  @override
  String vmPlanDeletesContainerSafeDefaultRecursive(Object p0) {
    return 'Deletes container \"$p0\" (safe default recursive=false refuses deletion if child datasets or snapshots exist).';
  }

  @override
  String get vmPlanCriticalRecursiveTruePermanentlyDestroys =>
      'CRITICAL: recursive=true permanently destroys child datasets, snapshots, and clones — cannot be recovered!';

  @override
  String get vmPlanForceTrueEnabledRunningContainer =>
      'force=true enabled: running container will be torn down first.';

  @override
  String vmPlanDeleteContainer(Object p0) {
    return 'Delete container #$p0';
  }

  @override
  String get vmPlanUpdateGlobalLxcSettings => 'Update Global LXC Settings';

  @override
  String get vmPlanUpdatesDefaultLxcContainerPool =>
      'Updates default LXC container pool, bridge interface, and IPv4/IPv6 bridge networks.';

  @override
  String get vmPlanUpdateGlobalLxcConfig => 'Update global LXC config';

  @override
  String get auditCheckTruenasOsVersion => 'TrueNAS OS Version';

  @override
  String get auditCheckDockerAppsPool => 'Docker Apps Pool';

  @override
  String get auditCheckEncryptedRemoteEndpoint => 'Encrypted Remote Endpoint';

  @override
  String get auditCheckStoragePoolRedundancy => 'Storage Pool Redundancy';

  @override
  String get auditCheckNoPools => 'No pools';

  @override
  String get auditCheckStripePool => 'STRIPE pool';

  @override
  String auditCheckProtected(Object p0) {
    return '$p0 protected';
  }

  @override
  String get auditCheckRecommendedMirrorRaidz1Raidz2Redunda =>
      'Recommended: Mirror / RAIDZ1 / RAIDZ2 redundancy';

  @override
  String get auditCheckNoStoragePoolCreatedYet => 'No storage pool created yet';

  @override
  String get auditCheckZeroRedundancyStripePoolDetected =>
      'Zero-redundancy STRIPE pool detected';

  @override
  String auditCheckPoolSProtected(Object p0) {
    return '$p0 pool(s) protected';
  }

  @override
  String get auditCheckZfsPoolCapacityHeadroom80 =>
      'ZFS Pool Capacity Headroom (< 80%)';

  @override
  String get auditCheckHealthy => 'Healthy';

  @override
  String get auditCheckRecommendedKeepZfsPoolUsage =>
      'Recommended: Keep ZFS pool usage below 80% to avoid fragmentation & write slowdown';

  @override
  String auditCheckPoolsOver80(String p0) {
    return 'Pools over 80%: $p0';
  }

  @override
  String get auditCheckAllStoragePoolsHaveHealthy =>
      'All storage pools have healthy capacity headroom (< 80%)';

  @override
  String get auditCheckScheduledZfsPoolScrub => 'Scheduled ZFS Pool Scrub';

  @override
  String auditCheckPools(Object p0, Object p1) {
    return '$p0/$p1 pools';
  }

  @override
  String get auditCheckRecommendedPeriodicScrubEnabledOn =>
      'Recommended: Periodic scrub enabled on every storage pool';

  @override
  String auditCheckEnabledOnAllPoolS(Object p0) {
    return 'Enabled on all $p0 pool(s)';
  }

  @override
  String auditCheckOnlyPoolSHaveA(Object p0, Object p1) {
    return 'Only $p0/$p1 pool(s) have a scrub schedule';
  }

  @override
  String get auditCheckDriveThermalsZfsIO => 'Drive Thermals & ZFS I/O Errors';

  @override
  String get auditCheck0Issues => '0 issues';

  @override
  String auditCheckIssueS(Object p0) {
    return '$p0 issue(s)';
  }

  @override
  String get auditCheckRecommendedDriveTemperatures50C =>
      'Recommended: Drive temperatures < 50°C and zero ZFS read/write/checksum errors';

  @override
  String get auditCheckAllDrivesCoolWith0 =>
      'All drives cool with 0 I/O errors';

  @override
  String get auditCheckEncryptedDatasetKeyBackup =>
      'Encrypted Dataset Key Backup';

  @override
  String auditCheckEncrypted(Object p0) {
    return '$p0 encrypted';
  }

  @override
  String get auditCheckReminderExportStoreZfsEncryption =>
      'Reminder: Export & store ZFS encryption keys offline via Config Vault';

  @override
  String auditCheckDetectedEncryptedDatasetSKeep(Object p0) {
    return 'Detected $p0 encrypted dataset(s); keep an offline key backup';
  }

  @override
  String get auditCheckSharedSpaceAutoSnapshotCoverage =>
      'Shared Space Auto-Snapshot Coverage';

  @override
  String auditCheckUncovered(Object p0) {
    return '$p0 uncovered';
  }

  @override
  String auditCheckActive(Object p0) {
    return '$p0 active';
  }

  @override
  String get auditCheckRecommendedEverySmbBackedDataset =>
      'Recommended: Every SMB-backed dataset covered by a periodic snapshot schedule';

  @override
  String auditCheckSharedDatasetsWithoutSnapshotSchedul(String p0) {
    return 'Shared datasets without snapshot schedule: $p0';
  }

  @override
  String auditCheckAllSharedDatasetsCoveredSchedule(Object p0) {
    return 'All shared datasets covered ($p0 schedule(s))';
  }

  @override
  String get auditCheckNoAutomaticSnapshotSchedulesConfigur =>
      'No automatic snapshot schedules configured';

  @override
  String get auditCheckZfsReplicationCloudSyncJobs =>
      'ZFS Replication & Cloud Sync Jobs';

  @override
  String auditCheckFailed(Object p0) {
    return '$p0 failed';
  }

  @override
  String get auditCheckRecommendedKeepOffsiteReplicationClo =>
      'Recommended: Keep offsite replication & cloud sync tasks passing';

  @override
  String get auditCheckUpsBatteryPowerProtection =>
      'UPS Battery Power Protection';

  @override
  String get auditCheckNotSet => 'Not set';

  @override
  String get auditCheckRecommendedConfigureUpsForClean =>
      'Recommended: Configure UPS for clean shutdown during power outages';

  @override
  String get auditCheckUpsConfiguredActive => 'UPS configured & active';

  @override
  String get auditCheckNoUpsConfigured => 'No UPS configured';

  @override
  String get auditCheckWebuiTlsCertificateValidity =>
      'WebUI TLS Certificate Validity';

  @override
  String auditCheckExpiredDAgo(Object p0) {
    return 'Expired ${p0}d ago';
  }

  @override
  String auditCheckDLeft(Object p0) {
    return '${p0}d left';
  }

  @override
  String get auditCheckRecommendedRenewTlsCertificateAt =>
      'Recommended: Renew TLS certificate at least 30 days before expiry (built-in certs do not auto-renew)';

  @override
  String auditCheckCertificateExpiredDaysAgo(Object p0, Object p1) {
    return 'Certificate \"$p0\" expired $p1 days ago';
  }

  @override
  String auditCheckCertificateValidForMoreDays(Object p0, Object p1) {
    return 'Certificate \"$p0\" valid for $p1 more days';
  }

  @override
  String get auditCheckWebuiForceHttpHttpsRedirect =>
      'WebUI Force HTTP -> HTTPS Redirect';

  @override
  String get auditCheckOff => 'Off';

  @override
  String get auditCheckRecommendedEnableHttpHttpsRedirect =>
      'Recommended: Enable HTTP -> HTTPS redirect in System -> General Settings';

  @override
  String get auditCheckHttpsRedirectEnabled => 'HTTPS redirect enabled';

  @override
  String get auditCheckHttpHttpsRedirectIsDisabled =>
      'HTTP -> HTTPS redirect is disabled';

  @override
  String get auditCheckAlertNotificationChannels =>
      'Alert Notification Channels';

  @override
  String get auditCheckNone => 'None';

  @override
  String get auditCheckRecommendedEnable1AlertService =>
      'Recommended: Enable >= 1 alert service (Email / Telegram / Webhook) so disk failures are never missed';

  @override
  String auditCheckAlertNotificationServiceSActive(Object p0) {
    return '$p0 alert notification service(s) active';
  }

  @override
  String get auditCheckNoExternalAlertNotificationService =>
      'No external alert notification service enabled';

  @override
  String get auditCheckSmbAnonymousGuestExposure =>
      'SMB Anonymous Guest Exposure';

  @override
  String auditCheckGuestOpen(Object p0) {
    return '$p0 guest-open';
  }

  @override
  String get auditCheckLocked => 'Locked';

  @override
  String get auditCheckRecommendedDisableGuestAccessOn =>
      'Recommended: Disable Guest Access on private SMB shares';

  @override
  String auditCheckGuestAccessibleSmbShares(String p0) {
    return 'Guest-accessible SMB shares: $p0';
  }

  @override
  String get auditCheckAllSmbSharesRequireAuthentication =>
      'All SMB shares require authentication';

  @override
  String get auditCheckUnrestrictedNfsExports => 'Unrestricted NFS Exports';

  @override
  String auditCheckUnrestricted(Object p0) {
    return '$p0 unrestricted';
  }

  @override
  String get auditCheckRecommendedRestrictNfsExportsBy =>
      'Recommended: Restrict NFS exports by authorized networks or hosts';

  @override
  String auditCheckNfsExportsWithNoNetwork(String p0) {
    return 'NFS exports with no network/host restriction: $p0';
  }

  @override
  String get auditCheckAdminTwoFactorAuth2fa => 'Admin Two-Factor Auth (2FA)';

  @override
  String get auditCheckDisabled => 'Disabled';

  @override
  String get auditCheckRecommendedEnableGlobal2faTotp =>
      'Recommended: Enable global 2FA (TOTP) for administrators';

  @override
  String get auditCheckEnabledGloballyOnTruenas =>
      'Enabled globally on TrueNAS';

  @override
  String get auditCheckDisabledEnableInSystemOps =>
      'Disabled (enable in System > 2FA & TLS)';

  @override
  String get auditCheckSshKeyOnlyNoRoot => 'SSH Key-Only & No-Root Hardening';

  @override
  String auditCheckNeedsHardening(String p0) {
    return '$p0 items need hardening';
  }

  @override
  String get auditCheckHardened => 'Hardened';

  @override
  String get auditCheckRecommendedDisableSshPasswordAuth =>
      'Recommended: Disable SSH password auth & direct root login (keys only)';

  @override
  String get auditCheckSshPasswordAuthRootLogin =>
      'SSH password auth & root login disabled';

  @override
  String get auditCheckOfficialTruenasUpdates => 'Official TrueNAS Updates';

  @override
  String get auditCheckChecking => 'Checking…';

  @override
  String get auditCheckUpToDate => 'Up to date';

  @override
  String get auditCheckRecommendedKeepTruenasOnThe =>
      'Recommended: Keep TrueNAS on the latest official stable release';

  @override
  String auditCheckUpdateAvailable(Object p0) {
    return 'Update available: $p0';
  }

  @override
  String get auditCheckCheckingForOfficialUpdates =>
      'Checking for official updates…';

  @override
  String get auditCheckDockerAppsHealthImagePinning =>
      'Docker Apps Health & Image Pinning';

  @override
  String auditCheckCrashed(Object p0) {
    return '$p0 crashed';
  }

  @override
  String auditCheckLatest(Object p0) {
    return '$p0 :latest';
  }

  @override
  String get auditCheckRecommendedZeroCrashedContainersAnd =>
      'Recommended: Zero CRASHED containers and pinned image tags instead of :latest in custom Compose apps';

  @override
  String auditCheckAllAppsHealthyWithPinned(Object p0) {
    return 'All $p0 apps healthy with pinned tags';
  }

  @override
  String auditCheckAppRuntimeImagePinningFinding(Object p0) {
    return '$p0 app runtime / image-pinning finding(s)';
  }

  @override
  String get auditCheckKvmVirtualMachinesHealth =>
      'KVM Virtual Machines Health';

  @override
  String auditCheckError(Object p0) {
    return '$p0 error';
  }

  @override
  String get auditCheckRecommendedReviewVmsReportingError =>
      'Recommended: Review VMs reporting ERROR (often PCIe/USB passthrough changes on stopped VMs)';

  @override
  String auditCheckVmsReportingError(String p0) {
    return 'VMs reporting ERROR: $p0';
  }

  @override
  String auditCheckAllVmsNormal(Object p0) {
    return 'All $p0 VMs normal';
  }

  @override
  String get auditCheckPhysicalNicLinkSpeed => 'Physical NIC Link Speed';

  @override
  String get auditCheckFullSpeed => 'Full speed';

  @override
  String get auditCheckRecommendedEnsurePhysicalNicsAre =>
      'Recommended: Ensure physical NICs are not downgraded to 100Mbps/10Mbps due to cabling';

  @override
  String auditCheckPotentialLinkSpeedDowngrade(String p0) {
    return 'Potential link-speed downgrade: $p0';
  }

  @override
  String get auditCheckActivePhysicalInterfacesNegotiatingN =>
      'Active physical interfaces negotiating normally';

  @override
  String get auditCheckEncryptedRemoteAccessEndpoint =>
      'Encrypted Remote Access Endpoint';

  @override
  String get auditCheckBound => 'Bound';

  @override
  String get auditCheckDetected => 'Detected';

  @override
  String get auditCheckRecommendedBindAVpnIp =>
      'Recommended: Bind a VPN IP or domain (Tailscale / ZeroTier / WireGuard / DDNS)';

  @override
  String auditCheckDetectedOnNasBindRemote(String p0) {
    return 'Detected on NAS ($p0) — bind remote address in PoolDeck';
  }

  @override
  String get auditCheckNotConfiguredYet => 'Not configured yet';

  @override
  String get auditCheckSmbFileSharingService => 'SMB File Sharing Service';

  @override
  String get auditCheckStopped => 'Stopped';

  @override
  String get auditCheckRunning => 'Running';

  @override
  String get auditCheckRecommendedRunningWhenSmbShares =>
      'Recommended: RUNNING when SMB shares exist';

  @override
  String get auditCheckUnknown => 'Unknown';

  @override
  String opsPlanEnableAutoTrim(Object p0) {
    return 'Enable Auto-TRIM on \"$p0\"';
  }

  @override
  String opsPlanDisableAutoTrim(Object p0) {
    return 'Disable Auto-TRIM on \"$p0\"';
  }

  @override
  String get opsPlanUnlockSummaryPassphrase =>
      'Loads the encryption passphrase into TrueNAS RAM and mounts the dataset. Your secret is never stored locally.';

  @override
  String get opsPlanUnlockSummaryHexKey =>
      'Loads the encryption hex key into TrueNAS RAM and mounts the dataset. Your secret is never stored locally.';

  @override
  String get opsPlanLockDatasetWarning =>
      'Ensure no containers or clients are actively writing to this dataset before locking.';

  @override
  String opsPlanStartServiceTitle(Object p0) {
    return 'Start Service \"$p0\"';
  }

  @override
  String opsPlanStopServiceTitle(Object p0) {
    return 'Stop Service \"$p0\"';
  }

  @override
  String get sharePlanProtectedDatasetAclWarning =>
      'Underlying dataset has complex ACL protection: only SMB share parameters are updated; filesystem ACLs stay untouched.';

  @override
  String get sharePlanGuestOkWarning =>
      'Note: Enabling anonymous guest access (guestok) allows passwordless LAN access; recommended only for read-only public folders.';

  @override
  String get sharePlanUpdateUserSummaryWithSsh =>
      'Updates profile, email, SSH public key, shell, SMB access, and group memberships. (SSH key satisfies passwordless anti-lockout requirements.)';

  @override
  String get sharePlanUpdateUserSummaryBasic =>
      'Updates profile, email, SSH public key, shell, SMB access, and group memberships.';

  @override
  String vmPlanActionStartTitle(Object p0) {
    return 'Start VM \"$p0\"';
  }

  @override
  String vmPlanActionStopTitle(Object p0) {
    return 'Graceful Shutdown (ACPI) \"$p0\"';
  }

  @override
  String vmPlanActionRestartTitle(Object p0) {
    return 'Restart VM \"$p0\"';
  }

  @override
  String vmPlanActionPoweroffTitle(Object p0) {
    return 'Force Power Off \"$p0\"';
  }

  @override
  String vmPlanActionGenericTitle(Object p0, Object p1) {
    return '$p0 \"$p1\"';
  }

  @override
  String vmPlanActionStartStep(Object p0) {
    return 'Start VM #$p0';
  }

  @override
  String vmPlanActionStopStep(Object p0) {
    return 'Graceful Shutdown (ACPI) #$p0';
  }

  @override
  String vmPlanActionRestartStep(Object p0) {
    return 'Restart VM #$p0';
  }

  @override
  String vmPlanActionPoweroffStep(Object p0) {
    return 'Force Power Off #$p0';
  }

  @override
  String vmPlanActionGenericStep(Object p0, Object p1) {
    return '$p0 #$p1';
  }

  @override
  String vmPlanActionStartSummary(Object p0) {
    return 'Sends Start VM command to \"$p0\".';
  }

  @override
  String vmPlanActionStopSummary(Object p0) {
    return 'Sends Graceful Shutdown (ACPI) command to \"$p0\".';
  }

  @override
  String vmPlanActionRestartSummary(Object p0) {
    return 'Sends Restart VM command to \"$p0\".';
  }

  @override
  String get vmPlanUpdateSummary =>
      'Updates VM CPU, memory, bootloader, and autostart settings.';

  @override
  String vmPlanCreateSummaryWithDevs(Object p0, Object p1) {
    return 'Creates KVM VM \"$p0\" with $p1 initial device(s).';
  }

  @override
  String vmPlanCreateSummaryNoDevs(Object p0) {
    return 'Creates KVM VM \"$p0\".';
  }

  @override
  String get auditCheckUnconfigured => 'Unconfigured';

  @override
  String get auditCheckCleared => 'Cleared';

  @override
  String get auditCheckSshWeakPasswordOnly => 'Password auth enabled';

  @override
  String get auditCheckSshWeakRootOnly => 'Root SSH login enabled';

  @override
  String get auditCheckSshWeakBoth =>
      'Password auth enabled; Root SSH login enabled';

  @override
  String get opsPlanSshAntiLockoutWarning =>
      'Anti-lockout warning: Current admin account has no SSH public key configured. Disabling password auth will lock out SSH login!';

  @override
  String opsPlanSshSummaryPwdOnFwdOn(Object p0) {
    return 'Port $p0 • Password Auth: Enabled • TCP Forwarding: Enabled';
  }

  @override
  String opsPlanSshSummaryPwdOnFwdOff(Object p0) {
    return 'Port $p0 • Password Auth: Enabled • TCP Forwarding: Disabled';
  }

  @override
  String opsPlanSshSummaryPwdOffFwdOn(Object p0) {
    return 'Port $p0 • Password Auth: Disabled • TCP Forwarding: Enabled';
  }

  @override
  String opsPlanSshSummaryPwdOffFwdOff(Object p0) {
    return 'Port $p0 • Password Auth: Disabled • TCP Forwarding: Disabled';
  }

  @override
  String opsPlanSelfSignedCertSummaryActivate(Object p0) {
    return 'Locally generates a $p0-day ECDSA P-256 self-signed X.509 v3 certificate, imports it via CERTIFICATE_CREATE_IMPORTED, and activates it for TrueNAS WebUI.';
  }

  @override
  String opsPlanSelfSignedCertSummaryImportOnly(Object p0) {
    return 'Locally generates a $p0-day ECDSA P-256 self-signed X.509 v3 certificate and imports it via CERTIFICATE_CREATE_IMPORTED.';
  }

  @override
  String auditCheckAppCrashedDetail(Object p0) {
    return 'Crashed: $p0';
  }

  @override
  String auditCheckAppLatestDetail(Object p0) {
    return 'Unpinned :latest image: $p0';
  }

  @override
  String get guardrailReasonSpecialVdev => 'Contains ZFS SPECIAL metadata vdev';

  @override
  String get guardrailReasonDedupVdev => 'Contains ZFS DEDUP vdev';

  @override
  String guardrailReasonDraidTopology(Object p0) {
    return 'Uses advanced dRAID topology ($p0)';
  }

  @override
  String guardrailReasonMixedDataVdevs(Object p0) {
    return 'Mixed data vdev types detected ($p0)';
  }

  @override
  String get guardrailReasonBlockZvol =>
      'Block storage volume (ZVOL) — manage in Storage or VM settings';

  @override
  String get guardrailReasonSystemInternal =>
      'TrueNAS internal system dataset (e.g. ix-apps / .system) — read-only protected';

  @override
  String get guardrailReasonEncryptedLocked =>
      'Encrypted dataset is currently locked';

  @override
  String get guardrailReasonPosixAcl =>
      'Uses POSIX/Linux permissions (commonly app or system data) — manage in native TrueNAS WebUI';

  @override
  String guardrailReasonComplexAceCount(Object p0) {
    return 'Contains $p0 custom ACL entries (exceeds simplified matrix)';
  }

  @override
  String get guardrailReasonDenyAce => 'Contains explicit DENY ACL rule';

  @override
  String get guardrailReasonCustomInheritance =>
      'Contains custom NFSv4 inheritance flags';

  @override
  String guardrailReasonExternalDirIdentity(Object p0) {
    return 'References external AD/LDAP identity ($p0)';
  }

  @override
  String guardrailReasonDirServiceUid(Object p0) {
    return 'References directory-service UID/GID ($p0)';
  }

  @override
  String get guardrailReasonExternalServiceGroupApps =>
      'Contains custom/service group ACL (apps (GID 568)) — protected to avoid breaking apps or shares';

  @override
  String guardrailReasonExternalServiceGroupGid(Object p0) {
    return 'Contains custom/service group ACL (GID $p0) — protected to avoid breaking apps or shares';
  }

  @override
  String get guardrailReasonExternalServiceUserApps =>
      'Contains service or non-family user ACL (apps (UID 568)) — protected to avoid breaking apps';

  @override
  String guardrailReasonExternalServiceUserUid(Object p0) {
    return 'Contains service or non-family user ACL (UID $p0) — protected to avoid breaking apps';
  }

  @override
  String get guardrailReasonInvalidMntPath =>
      'Host mount path must reside under /mnt/<pool>/... and cannot contain \"..\".';

  @override
  String get authErrInvalidCredentials =>
      'Incorrect username or password. Please check your credentials and try again.';

  @override
  String get authErrApiKeyRejected =>
      'API key was rejected by TrueNAS. Verify the key is active and valid.';

  @override
  String authErrUnsupportedVersion(Object p0) {
    return 'TrueNAS $p0 does not expose a compatible /api/current JSON-RPC interface. Upgrading to TrueNAS 25.10 or newer is recommended.';
  }

  @override
  String get authErrUnsupportedNoEndpoint =>
      'TrueNAS JSON-RPC endpoint (/api/current) was not found. Check the address or upgrade to TrueNAS 25.10 or newer.';

  @override
  String get authErrPermissionDenied =>
      'Permission denied by TrueNAS for this account.';

  @override
  String get authErrConnectionRefused =>
      'Could not connect to TrueNAS (connection refused). Check IP, port, and TLS setting.';

  @override
  String get authErrNetworkTimeout =>
      'Connection to TrueNAS timed out. Check your LAN or remote tunnel.';

  @override
  String get authErrHostLookupFailed =>
      'Could not resolve hostname. Try entering the LAN IP address directly.';

  @override
  String get authErrTlsHandshakeFailed =>
      'TLS handshake failed. If this port does not use HTTPS, turn off TLS (WSS).';

  @override
  String get authErrNoSavedApiKey =>
      'No saved API key for this server (e.g. Read-Only password session). Enter your password below to reconnect.';

  @override
  String get authErrUnknownFallback => 'Connection failed.';

  @override
  String get valErrPoolNameEmpty => 'Pool name cannot be empty.';

  @override
  String get valErrPoolNameInvalid =>
      'Pool name must start with a letter and contain only letters, digits, \"_\", \"-\", or \".\".';

  @override
  String get valErrPoolDisksInsufficient =>
      'Select more drives for the chosen redundancy level.';

  @override
  String valErrPoolDisksInsufficientDetail(Object p0) {
    return 'Select more drives for the chosen redundancy level ($p0).';
  }

  @override
  String get valErrSpaceNameEmpty => 'Space name cannot be empty.';

  @override
  String get valErrSpaceNameInvalid =>
      'Use English letters, numbers, spaces, \"-\", \"_\", or \".\" (start with a letter or number).';

  @override
  String valErrSpaceNameDuplicate(Object p0) {
    return 'A shared space named \"$p0\" already exists.';
  }

  @override
  String get valErrAppNameEmpty => 'App name cannot be empty.';

  @override
  String get valErrAppNameInvalid =>
      'App name must use lowercase letters, numbers, and hyphens, starting with a letter.';

  @override
  String get valErrHostPortInvalid =>
      'Host port must be between 1024 and 65535.';

  @override
  String valErrHostPortInUse(Object p0) {
    return 'Port $p0 is already used by another TrueNAS app.';
  }

  @override
  String get valErrMountPathInvalid => 'Storage path must start with /mnt/.';

  @override
  String get valErrTailscaleKeyInvalid =>
      'Paste a valid Tailscale Auth Key starting with tskey-auth-.';

  @override
  String get valErrZerotierIdInvalid =>
      'Enter a 16-character hexadecimal ZeroTier Network ID.';

  @override
  String get valErrUsernameInvalid =>
      'Username must be lowercase English letters, digits, \"_\" or \"-\".';

  @override
  String get valErrPasswordTooShort =>
      'Password must be at least 8 characters.';

  @override
  String get valErrPasswordMismatch => 'Passwords do not match.';

  @override
  String get valErrInvalidUrl => 'URL must start with http:// or https://.';

  @override
  String get poolTopoDefault => 'ZFS Pool';

  @override
  String poolTopoMultiMirror(Object p0) {
    return 'Multi-way Mirror ($p0 drives)';
  }

  @override
  String poolTopoDualMirror(Object p0) {
    return 'Mirrored Protection ($p0 drives)';
  }

  @override
  String poolTopoRaidz1(Object p0) {
    return '1-Drive Redundancy ($p0 drives)';
  }

  @override
  String poolTopoRaidz2(Object p0) {
    return '2-Drive Redundancy ($p0 drives)';
  }

  @override
  String poolTopoRaidz3(Object p0) {
    return '3-Drive Redundancy ($p0 drives)';
  }

  @override
  String poolTopoStripe(Object p0) {
    return 'No Redundancy ($p0 drives)';
  }

  @override
  String poolTopoMixed(Object p0) {
    return 'Mixed Array ($p0 drives)';
  }

  @override
  String poolTopoExtraSpecial(Object p0) {
    return '+ $p0 Metadata (CRITICAL)';
  }

  @override
  String poolTopoExtraDedup(Object p0) {
    return '+ $p0 Dedup (CRITICAL)';
  }

  @override
  String poolTopoExtraCache(Object p0) {
    return '+ $p0 read cache (L2ARC)';
  }

  @override
  String poolTopoExtraLog(Object p0) {
    return '+ $p0 write log (SLOG)';
  }

  @override
  String poolTopoExtraSpare(Object p0) {
    return '+ $p0 spare';
  }

  @override
  String get smartModeShortTitle => 'Short Self-Test';

  @override
  String get smartModeLongTitle => 'Long Self-Test';

  @override
  String get smartModeConveyanceTitle => 'Conveyance Test';

  @override
  String get smartModeShortBadge => 'SHORT';

  @override
  String get smartModeLongBadge => 'LONG';

  @override
  String get smartModeConveyanceBadge => 'CONVEYANCE';

  @override
  String get smartModeShortDesc =>
      '2–5 minutes. Quick electrical & mechanical health check; recommended weekly.';

  @override
  String get smartModeLongDesc =>
      'Hours-long full surface scan for latent bad sectors; recommended monthly offset from Scrub.';

  @override
  String get smartModeConveyanceDesc =>
      '5–15 minutes. Detects shipping damage on new ATA/SATA HDDs (automatically skips NVMe/USB).';

  @override
  String get smartScopeAllDisks => 'All compatible drives (excl. USB)';

  @override
  String get smartScopeAllHddOnly => 'Mechanical HDDs only (skip SSD/NVMe)';

  @override
  String get smartScopeSelectedSerials =>
      'Specific drives by serial (drift-proof)';

  @override
  String get smartTargetAllShort => 'All compatible disks';

  @override
  String get smartTargetHddShort => 'HDDs only';

  @override
  String get smartTargetSelectedEmpty => 'Selected disks';

  @override
  String smartTargetSelectedCount(Object p0, Object p1) {
    return '$p0 drive(s) ($p1)';
  }

  @override
  String get diskHealthBadgeFaulted => 'Faulted';

  @override
  String get diskHealthBadgeSmartAlert => 'SMART Alert';

  @override
  String get diskHealthBadgeOverheat => 'Overheat';

  @override
  String get diskHealthBadgeDriveAlert => 'Drive Alert';

  @override
  String get diskHealthBadgeIoErrors => 'I/O Errors';

  @override
  String get diskHealthBadgeAlert => 'Alert';

  @override
  String get diskHealthBadgeWarm => 'Warm';

  @override
  String get diskHealthBadgeHealthy => 'Healthy';

  @override
  String get diskHealthHeadlineCritical =>
      'Critical drive anomaly detected — inspect and back up promptly';

  @override
  String get diskHealthHeadlineAttention =>
      'Drive telemetry requires attention';

  @override
  String get diskHealthHeadlineHealthy =>
      'Native health telemetry normal (no ZFS errors, overheat, or SMART alerts)';

  @override
  String get composeRiskPrivilegedTitle =>
      'HIGH RISK: Privileged container mode';

  @override
  String get composeRiskCapsTitle =>
      'HIGH RISK: Dangerous Linux kernel capabilities (cap_add)';

  @override
  String get composeRiskHostNsTitle =>
      'HIGH RISK: Host namespace sharing (pid/ipc/uts: host)';

  @override
  String get composeRiskSecOptTitle =>
      'HIGH RISK: Kernel isolation disabled (seccomp/apparmor/systempaths: unconfined)';

  @override
  String get composeRiskDevicesTitle =>
      'HIGH RISK: Raw host device passthrough (devices)';

  @override
  String get composeRiskDockerSockTitle =>
      'HIGH RISK: Docker socket mounted (/var/run/docker.sock)';

  @override
  String get composeRiskHostMountTitle =>
      'HIGH RISK: Sensitive host system path mounted';

  @override
  String get composeRiskHostNetTitle =>
      'Notice: Uses host network mode (network_mode: host)';

  @override
  String get composeRiskLatestTagTitle =>
      'Notice: Floating image tag (:latest)';

  @override
  String get composeRiskRootUserTitle =>
      'Notice: Container runs explicitly as root (UID 0)';

  @override
  String get composeRiskWeakPwdTitle =>
      'Notice: Weak default password in environment variables';

  @override
  String get composeRiskReservedPortTitle =>
      'Notice: Privileged (<1024) or reserved TrueNAS port';

  @override
  String composeRiskPrivilegedDesc(Object p0) {
    return 'Service \"$p0\" requests privileged mode, granting near-full host kernel access. Only confirm for trusted tools.';
  }

  @override
  String composeRiskCapsDesc(Object p0, Object p1) {
    return 'Service \"$p0\" requests dangerous Linux capabilities$p1, which may allow container escape or bypassing host permissions.';
  }

  @override
  String composeRiskHostNsDesc(Object p0, Object p1) {
    return 'Service \"$p0\" shares host kernel namespaces$p1, allowing direct visibility or interference with host processes.';
  }

  @override
  String composeRiskSecOptDesc(Object p0, Object p1) {
    return 'Service \"$p0\" disables kernel confinement$p1, widening container escape risk.';
  }

  @override
  String composeRiskDevicesDesc(Object p0, Object p1) {
    return 'Service \"$p0\" passes through raw host hardware/disks$p1, bypassing ZFS isolation.';
  }

  @override
  String composeRiskDockerSockDesc(Object p0) {
    return 'Service \"$p0\" mounts /var/run/docker.sock, giving full control over all Docker containers on TrueNAS.';
  }

  @override
  String composeRiskHostMountDesc(Object p0, Object p1) {
    return 'Service \"$p0\" mounts sensitive host path$p1, risking accidental reads or modification of TrueNAS OS files.';
  }

  @override
  String composeRiskHostNetDesc(Object p0) {
    return 'Service \"$p0\" shares the NAS host network stack directly.';
  }

  @override
  String composeRiskLatestTagDesc(Object p0, Object p1) {
    return 'Service \"$p0\" uses an unpinned :latest image$p1; behavior may change unexpectedly on repull.';
  }

  @override
  String composeRiskRootUserDesc(Object p0, Object p1) {
    return 'Service \"$p0\" runs explicitly as root$p1; consider TrueNAS apps (568:568) when mounting shared spaces.';
  }

  @override
  String composeRiskWeakPwdDesc(Object p0, Object p1) {
    return 'Service \"$p0\" environment variable$p1 uses a weak default password. Change it immediately after deploy.';
  }

  @override
  String composeRiskReservedPortDesc(Object p0, Object p1) {
    return 'Service \"$p0\" maps a privileged (<1024) or reserved TrueNAS port$p1; a safe high port has been suggested.';
  }

  @override
  String get curatedBestForImmich =>
      'Best Google Photos replacement backed by TrueNAS Official Catalog for 1-click upgrades & rollbacks';

  @override
  String get curatedBestForJellyfin =>
      'Open-source hardware-accelerated home cinema backed by Official Catalog; pairs great with Infuse & Smart TVs';

  @override
  String get curatedBestForQbittorrent =>
      'Clean BT/PT download engine mounted to Shared Spaces, backed by TrueNAS Official Catalog';

  @override
  String get curatedBestForTailscale =>
      'Effortless zero-config mesh VPN with smooth mobile direct peer-to-peer access';

  @override
  String get curatedBestForZerotier =>
      'Supports self-hosted Moon relays and virtual Layer-2 LAN for complex networks';

  @override
  String get curatedBestForSyncthing =>
      'Zero-cloud-fee encrypted friend-to-friend off-site disaster recovery with obfuscated filenames';

  @override
  String get curatedBestForFilebrowser =>
      'Ultra-lightweight web file manager & quick temporary link sharing out of the box';

  @override
  String get curatedBestForOpenlist =>
      'Multi-cloud-drive aggregator & WebDAV mounter unifying local NAS and cloud storage';

  @override
  String get mailPresetQqLabel => 'QQ Mail';

  @override
  String get mailPresetQqHint =>
      'Enter the 16-char SMTP Authorization Code from QQ Mail Settings → Account → POP3/SMTP (not your QQ password).';

  @override
  String get mailPreset163Label => 'NetEase 163 Mail';

  @override
  String get mailPreset163Hint =>
      'Enter the client Authorization Code generated after enabling SMTP in NetEase 163 Mail.';

  @override
  String get mailPresetGmailLabel => 'Gmail (App Password)';

  @override
  String get mailPresetGmailHint =>
      'Use a 16-character Google App Password generated in your Google Account Security settings.';

  @override
  String get mailPresetOutlookLabel => 'Outlook / Office 365';

  @override
  String get mailPresetOutlookHint =>
      'Uses port 587 STARTTLS encryption with SMTP authentication.';

  @override
  String get mailPresetCustomLabel => 'Custom SMTP Server';

  @override
  String get mailPresetCustomHint =>
      'Manually enter your SMTP host, port, and encryption mode (SSL/465 or TLS/587 recommended).';

  @override
  String cronSummaryHourly(Object p0) {
    return 'Hourly (:$p0)';
  }

  @override
  String cronSummaryDaily(Object p0, Object p1) {
    return 'Daily $p0:$p1';
  }

  @override
  String cronSummaryWeekly(Object p0, Object p1, Object p2) {
    return 'Weekly($p0) $p1:$p2';
  }

  @override
  String cronSummaryMonthly(Object p0, Object p1, Object p2) {
    return 'Monthly day $p0 $p1:$p2';
  }

  @override
  String get scrutinyAttrReallocated => 'SMART 5 Reallocated Sectors';

  @override
  String get scrutinyAttrSpinRetry => 'SMART 10 Spin Retry Count';

  @override
  String get scrutinyAttrEndToEnd => 'SMART 184 End-to-End Error';

  @override
  String get scrutinyAttrUncorrectable => 'SMART 187 Reported Uncorrectable';

  @override
  String get scrutinyAttrCmdTimeout => 'SMART 188 Command Timeout';

  @override
  String get scrutinyAttrReallocEvent => 'SMART 196 Reallocated Events';

  @override
  String get scrutinyAttrPending => 'SMART 197 Current Pending Sectors';

  @override
  String get scrutinyAttrOfflineUnc => 'SMART 198 Offline Uncorrectable';

  @override
  String get scrutinyAttrUdmaCrc => 'SMART 199 UDMA CRC Errors';

  @override
  String get scrutinyAttrNvmeSpare => 'NVMe Available Spare';

  @override
  String get scrutinyAttrNvmeUsed => 'NVMe Percentage Used';

  @override
  String get scrutinyAttrNvmeMediaErr => 'NVMe Media Errors';

  @override
  String get scrutinyAttrNvmeCritWarn => 'NVMe Critical Warning';

  @override
  String scrutinyAttrGeneric(Object p0) {
    return 'SMART Attribute $p0';
  }

  @override
  String scrutinyPowerOnYears(Object p0, Object p1) {
    return '${p0}h (~$p1 yr)';
  }

  @override
  String scrutinyPowerOnDays(Object p0, Object p1) {
    return '${p0}h (${p1}d)';
  }

  @override
  String get extStoreCasaOsDesc =>
      'Official CasaOS community app store (~180 home apps, lightweight release ZIP ~1.5 MB).';

  @override
  String get extStoreLinuxServerDesc =>
      '240+ curated LinuxServer.io container apps (continuously maintained, ~2.9 MB).';

  @override
  String get extStoreBigBearDesc =>
      'Popular bilingual community app store (~150 apps, lightweight release ZIP ~0.2 MB).';

  @override
  String get extStoreWisdomSkyDesc =>
      'Curated third-party self-hosted app store maintained by WisdomSky (~60 apps, ~1.3 MB).';

  @override
  String get carePackTzTitle => 'Timezone, NTP & Force HTTPS';

  @override
  String carePackTzDone(Object p0) {
    return 'Timezone ($p0), NTP & Force HTTPS are active';
  }

  @override
  String carePackTzPending(Object p0, Object p1) {
    return 'Set timezone ($p0), NTP ($p1) & enforce WebUI HTTPS redirect';
  }

  @override
  String get carePackScrubTitle => 'Monthly Pool Data Integrity Scrub';

  @override
  String get carePackScrubDone =>
      'All storage pools have scheduled integrity scrubs enabled';

  @override
  String carePackScrubPending(Object p0) {
    return 'Schedule monthly Scrub (1st at 02:00) for $p0';
  }

  @override
  String get carePackTrimTitle => 'All-SSD Pool Auto-TRIM Optimization';

  @override
  String get carePackTrimDone =>
      'All SSD pools already have Auto-TRIM enabled (or HDD pools detected)';

  @override
  String carePackTrimPending(Object p0) {
    return 'Enable Auto-TRIM on all-SSD pool(s): $p0';
  }

  @override
  String get carePackSmartTitle =>
      'Scheduled Disk Self-Tests (Weekly Short + Monthly Long)';

  @override
  String carePackSmartDone(Object p0) {
    return '$p0 scheduled S.M.A.R.T. self-test(s) active';
  }

  @override
  String get carePackSmartPending =>
      'Schedule serial-pinned weekly Short & monthly Long SMART tests (offset from Scrub)';

  @override
  String ucPlanWipeTitle(Object p0) {
    return 'Quick-Wipe Unused Drive \"$p0\"';
  }

  @override
  String ucPlanWipeSummary(Object p0) {
    return 'Erases existing partition tables and stale ZFS labels on \"$p0\" so it can join a new pool.';
  }

  @override
  String ucPlanWipeStep(Object p0) {
    return 'Quick-wipe drive $p0 (QUICK mode)';
  }

  @override
  String ucPlanWipeWarn(Object p0) {
    return 'QUICK wipe erases partition tables and filesystem signatures on $p0. Existing data will be lost!';
  }

  @override
  String ucPlanCreatePoolTitle(Object p0) {
    return 'Create Storage Pool \"$p0\"';
  }

  @override
  String ucPlanCreatePoolSummary(Object p0, Object p1, Object p2) {
    return 'Format $p0 drive(s) as $p1 and bring ZFS pool \"$p2\" online.';
  }

  @override
  String ucPlanCreatePoolStep(Object p0, Object p1, Object p2) {
    return 'Create $p0 storage pool \"$p1\" on $p2';
  }

  @override
  String get ucPlanCreatePoolWarnErase =>
      'Warning: Creating a storage pool will ERASE ALL EXISTING DATA on the selected drives. This cannot be undone!';

  @override
  String get ucPlanCreatePoolWarnStripe =>
      'CRITICAL RISK: Zero-redundancy STRIPE offers NO fault tolerance — losing any single drive loses the entire pool!';

  @override
  String get ucPlanCreatePoolWarnMixedSize =>
      'Mixed drive sizes detected: pool aligns to the smallest drive capacity.';

  @override
  String get ucPlanCreatePoolWarnNwayMirror =>
      'N-way Mirror notice: usable capacity equals a single drive when mirroring 3+ drives.';

  @override
  String ucPlanCreateSpaceTitle(Object p0) {
    return 'Create Shared Space \"$p0\"';
  }

  @override
  String get ucPlanCreateSpaceSummarySnaps =>
      'Creates dataset, sets family permissions, publishes SMB folder, starts SMB, and enables daily snapshots.';

  @override
  String get ucPlanCreateSpaceSummaryBasic =>
      'Creates dataset, sets family permissions, publishes SMB folder, and starts SMB service.';

  @override
  String ucPlanCreateSpaceStepDataset(Object p0) {
    return 'Create protected ZFS dataset \"$p0\"';
  }

  @override
  String get ucPlanCreateSpaceStepAcl =>
      'Apply Family Permission Matrix (NFSv4 ACL)';

  @override
  String ucPlanCreateSpaceStepSmb(Object p0) {
    return 'Publish SMB network folder \"$p0\"';
  }

  @override
  String get ucPlanCreateSpaceStepSmbSvc =>
      'Ensure Windows/Mac file sharing service (SMB) is running';

  @override
  String ucPlanCreateSpaceStepSnaps(Object p0) {
    return 'Enable daily Time-Machine snapshots (keep $p0 days)';
  }

  @override
  String ucPlanUpdatePermTitle(Object p0) {
    return 'Update Permissions for \"$p0\"';
  }

  @override
  String get ucPlanUpdatePermSummary =>
      'Updates family member Read/Write/Hidden access recursively using native NFSv4 ACL while preserving system & app permissions.';

  @override
  String ucPlanUpdatePermSummaryDiff(Object p0) {
    return 'Permission changes: $p0';
  }

  @override
  String ucPlanUpdatePermStep(Object p0) {
    return 'Apply updated Family Permission Matrix recursively to $p0';
  }

  @override
  String ucPlanResetPwdTitle(Object p0) {
    return 'Reset Password for \"$p0\"';
  }

  @override
  String ucPlanResetPwdSummary(Object p0) {
    return 'Updates the SMB & local password for \"$p0\".';
  }

  @override
  String ucPlanResetPwdStep(Object p0) {
    return 'Update password for user \"$p0\"';
  }

  @override
  String ucPlanDeleteMemberTitle(Object p0) {
    return 'Delete Family Member \"$p0\"';
  }

  @override
  String ucPlanDeleteMemberSummary(Object p0) {
    return 'Permanently removes local SMB account \"$p0\". Files already stored in Shared Spaces are not deleted.';
  }

  @override
  String ucPlanDeleteMemberStep(Object p0, Object p1) {
    return 'Delete local user \"$p0\" (UID $p1)';
  }

  @override
  String get ucPlanDeleteMemberWarn =>
      'Only the login account is deleted; existing files remain intact in Shared Spaces.';

  @override
  String ucPlanDeleteSpaceTitle(Object p0) {
    return 'Delete Shared Space \"$p0\"';
  }

  @override
  String ucPlanDeleteSpaceSummary(Object p0) {
    return 'Removes SMB shares and permanently deletes dataset \"$p0\" and all files inside it.';
  }

  @override
  String ucPlanDeleteSpaceStepSnap(Object p0) {
    return 'Remove automatic snapshot task for \"$p0\"';
  }

  @override
  String ucPlanDeleteSpaceStepSmb(Object p0) {
    return 'Remove SMB share \"$p0\"';
  }

  @override
  String ucPlanDeleteSpaceStepDs(Object p0) {
    return 'Permanently delete ZFS dataset \"$p0\"';
  }

  @override
  String ucPlanDeleteSpaceWarn(Object p0) {
    return 'CRITICAL: Permanently erases all data and snapshots inside \"$p0\" — cannot be undone!';
  }

  @override
  String ucPlanInitDockerTitle(Object p0) {
    return 'Initialize Docker Apps Engine on \"$p0\"';
  }

  @override
  String get ucPlanInitDockerSummary =>
      'Configures TrueNAS official Docker Apps storage pool (creates ix-apps system dataset).';

  @override
  String ucPlanInitDockerStep(Object p0) {
    return 'Configure TrueNAS Docker Apps pool \"$p0\"';
  }

  @override
  String ucPlanInstallOfficialTitle(Object p0, Object p1) {
    return 'Install Official App $p0 (\"$p1\")';
  }

  @override
  String ucPlanInstallOfficialSummary(Object p0) {
    return 'Installs \"$p0\" directly from the official TrueNAS Catalog with 1-click upgrades, version rollbacks, and managed migrations.';
  }

  @override
  String ucPlanInstallOfficialStep(Object p0, Object p1) {
    return 'Install official TrueNAS app $p0 as \"$p1\"';
  }

  @override
  String ucPlanGrantAppAclStep(Object p0) {
    return 'Grant app service account (UID 568) access to $p0';
  }

  @override
  String ucPlanRollbackAppTitle(Object p0, Object p1) {
    return 'Roll Back App \"$p0\" to $p1';
  }

  @override
  String ucPlanRollbackAppSummary(Object p0, Object p1) {
    return 'Rolls back official app \"$p0\" to catalog version $p1.';
  }

  @override
  String ucPlanRollbackAppStep(Object p0, Object p1) {
    return 'Roll back official app \"$p0\" to $p1';
  }

  @override
  String get ucPlanRollbackAppWarn =>
      'Rolling back app snapshots may revert internal app configuration changes made after that version.';

  @override
  String ucPlanConvertCustomTitle(Object p0) {
    return 'Convert \"$p0\" to Custom Compose';
  }

  @override
  String ucPlanConvertCustomSummary(Object p0) {
    return 'Converts official app \"$p0\" into an editable Custom Docker Compose app.';
  }

  @override
  String ucPlanConvertCustomStep(Object p0) {
    return 'Convert \"$p0\" to Custom Compose';
  }

  @override
  String get ucPlanConvertCustomWarn =>
      'This conversion is one-way and cannot be reversed back into the official catalog.';

  @override
  String ucPlanPullImagesTitle(Object p0) {
    return 'Update Container Images for \"$p0\"';
  }

  @override
  String ucPlanPullImagesSummary(Object p0) {
    return 'Pulls newer Docker images and redeploys \"$p0\" while keeping your mounted pool data intact.';
  }

  @override
  String ucPlanPullImagesStep(Object p0) {
    return 'Pull latest images and redeploy \"$p0\"';
  }

  @override
  String ucPlanDeployComposeTitle(Object p0) {
    return 'Deploy Custom Compose \"$p0\"';
  }

  @override
  String get ucPlanDeployComposeSummary =>
      'Deploys your TrueNAS-adapted Docker Compose stack via the official TrueNAS app.create API.';

  @override
  String ucPlanDeployComposeStep(Object p0) {
    return 'Deploy adapted Custom Compose app \"$p0\"';
  }

  @override
  String ucPlanUpdateComposeTitle(Object p0) {
    return 'Update Custom Compose: $p0';
  }

  @override
  String ucPlanUpdateComposeSummary(Object p0) {
    return 'Apply edited Compose YAML to \"$p0\" via official TrueNAS app.update.';
  }

  @override
  String ucPlanUpdateComposeStep(Object p0) {
    return 'Update Docker Compose configuration and redeploy \"$p0\"';
  }

  @override
  String ucPlanInstallCuratedTitle(Object p0, Object p1) {
    return 'Install $p0 (\"$p1\")';
  }

  @override
  String get ucPlanInstallCuratedSummary =>
      'Deploys PoolDeck audited, version-pinned Custom Compose app via the official TrueNAS API.';

  @override
  String ucPlanInstallCuratedStep(Object p0) {
    return 'Deploy audited Custom Compose app \"$p0\"';
  }

  @override
  String ucPlanStartAppTitle(Object p0) {
    return 'Start App \"$p0\"';
  }

  @override
  String ucPlanStopAppTitle(Object p0) {
    return 'Stop App \"$p0\"';
  }

  @override
  String ucPlanStartAppSummary(Object p0) {
    return 'Starts the Docker containers for \"$p0\".';
  }

  @override
  String ucPlanStopAppSummary(Object p0) {
    return 'Stops the Docker containers for \"$p0\" without deleting data.';
  }

  @override
  String ucPlanStartAppStep(Object p0) {
    return 'Start TrueNAS app \"$p0\"';
  }

  @override
  String ucPlanStopAppStep(Object p0) {
    return 'Stop TrueNAS app \"$p0\"';
  }

  @override
  String ucPlanRestartAppTitle(Object p0) {
    return 'Restart / Redeploy App \"$p0\"';
  }

  @override
  String ucPlanRestartAppSummary(Object p0) {
    return 'Redeploys / restarts containers for \"$p0\" without deleting personal data.';
  }

  @override
  String ucPlanRestartAppStep(Object p0) {
    return 'Restart TrueNAS app \"$p0\"';
  }

  @override
  String ucPlanUpgradeAppTitle(Object p0) {
    return 'Upgrade App \"$p0\"';
  }

  @override
  String ucPlanUpgradeAppSummary(Object p0) {
    return 'Upgrades \"$p0\" via the official TrueNAS app upgrade pipeline.';
  }

  @override
  String ucPlanUpgradeAppStep(Object p0) {
    return 'Upgrade TrueNAS app \"$p0\"';
  }

  @override
  String ucPlanRemoveAppTitle(Object p0) {
    return 'Remove App \"$p0\"';
  }

  @override
  String ucPlanRemoveAppSummary(Object p0) {
    return 'Removes the Docker app container and stack config for \"$p0\" while keeping your mounted storage pool files intact.';
  }

  @override
  String ucPlanRemoveAppStep(Object p0) {
    return 'Delete TrueNAS app \"$p0\"';
  }

  @override
  String ucPlanMountedFolderWarn(Object p0) {
    return 'Mounted folder: $p0 (existing ZFS files remain intact)';
  }

  @override
  String ucPlanAccessPortWarn(Object p0) {
    return 'Access port: $p0';
  }

  @override
  String ucPlanOfflineDriveTitle(Object p0) {
    return 'Safely Offline Faulty Drive ($p0)';
  }

  @override
  String ucPlanOfflineDriveSummary(Object p0) {
    return 'Detaches failing drive \"$p0\" cleanly from ZFS before physical removal.';
  }

  @override
  String ucPlanOfflineDriveStep(Object p0, Object p1) {
    return 'Offline faulty drive $p0 in pool \"$p1\"';
  }

  @override
  String ucPlanReplaceDriveTitle(Object p0, Object p1, Object p2) {
    return 'Replace $p0 → $p1 ($p2)';
  }

  @override
  String ucPlanReplaceDriveSummary(Object p0) {
    return 'Formats the spare drive \"$p0\" and starts ZFS data rebuild (Resilver) to restore pool redundancy.';
  }

  @override
  String ucPlanReplaceDriveStep(Object p0, Object p1) {
    return 'Replace faulty drive $p0 with $p1 and start ZFS Resilver';
  }

  @override
  String ucPlanReplaceDriveWarn(Object p0) {
    return 'Drive \"$p0\" will be formatted and all existing data on it will be erased before rebuilding.';
  }

  @override
  String ucPlanDeleteSnapTitle(Object p0) {
    return 'Delete Snapshot \"$p0\"';
  }

  @override
  String ucPlanDeleteSnapSummary(Object p0) {
    return 'Permanently deletes historical snapshot \"$p0\". Current live files are unaffected.';
  }

  @override
  String ucPlanDeleteSnapStep(Object p0) {
    return 'Delete ZFS snapshot \"$p0\"';
  }

  @override
  String get ucPlanDeleteSnapWarn =>
      'Deleting this snapshot cannot be undone (current live files remain safe).';

  @override
  String ucPlanTakeSnapTitle(Object p0) {
    return 'Take Instant Snapshot ($p0)';
  }

  @override
  String ucPlanTakeSnapSummary(Object p0) {
    return 'Capture a zero-copy point-in-time snapshot of \"$p0\" instantly.';
  }

  @override
  String ucPlanTakeSnapStep(Object p0) {
    return 'Create ZFS snapshot \"$p0\"';
  }

  @override
  String ucPlanTimeMachinePolicyTitle(Object p0) {
    return 'Update Time Machine Policy ($p0)';
  }

  @override
  String ucPlanTimeMachineOffSummary(Object p0) {
    return 'Turn off automatic snapshots for \"$p0\" (existing snapshots are preserved).';
  }

  @override
  String ucPlanTimeMachineOnSummary(Object p0) {
    return 'Configure TrueNAS automatic ZFS snapshots for \"$p0\" so accidentally deleted files can be recovered anytime.';
  }

  @override
  String ucPlanTimeMachineOffStep(Object p0) {
    return 'Remove automatic snapshot schedule for \"$p0\"';
  }

  @override
  String ucPlanTimeMachineOnStep(Object p0) {
    return 'Configure automatic ZFS snapshot schedule for \"$p0\"';
  }

  @override
  String ucPlanSafeCloneTitle(Object p0) {
    return 'Safe Clone Recovery ($p0)';
  }

  @override
  String ucPlanSafeCloneSummary(Object p0) {
    return 'Recommended & non-destructive: mounts snapshot \"$p0\" as a temporary recovery folder without overwriting live files.';
  }

  @override
  String ucPlanSafeCloneStep(Object p0, Object p1) {
    return 'Clone snapshot \"$p0\" to \"$p1\"';
  }

  @override
  String ucPlanRollbackSnapTitle(Object p0) {
    return 'In-Place Rollback to \"$p0\"';
  }

  @override
  String ucPlanRollbackSnapSummary(Object p0) {
    return 'Rewinds the entire space back to \"$p0\"; all newer changes after this snapshot will be permanently lost!';
  }

  @override
  String ucPlanRollbackSnapStep(Object p0, Object p1) {
    return 'Rollback dataset \"$p0\" to $p1';
  }

  @override
  String get ucPlanRollbackSnapWarn =>
      'CRITICAL: In-place rollback PERMANENTLY DESTROYS all changes made AFTER this snapshot! Prefer Safe Clone Recovery.';

  @override
  String get ucPlanRollbackSnapNewerWarn =>
      'Any newer snapshots taken after this point may prevent rollback unless removed first.';

  @override
  String ucPlanSyncthingPairTitle(Object p0) {
    return 'Pair Encrypted Off-site Backup → $p0';
  }

  @override
  String ucPlanSyncthingHostTitle(Object p0) {
    return 'Host Encrypted Vault for $p0';
  }

  @override
  String ucPlanSyncthingPairSummary(Object p0) {
    return 'Pairs with friend \"$p0\" using end-to-end content and filename encryption so the remote NAS never sees plaintext.';
  }

  @override
  String ucPlanSyncthingHostSummary(Object p0) {
    return 'Hosts an encrypted receive-only blind vault for friend \"$p0\".';
  }

  @override
  String ucPlanSyncthingAddDeviceStep(Object p0) {
    return 'Add Syncthing peer device \"$p0\"';
  }

  @override
  String ucPlanSyncthingShareFolderStep(Object p0) {
    return 'Configure encrypted Syncthing folder \"$p0\"';
  }

  @override
  String get ucPlanCarePackTitle => 'Apply Recommended Care Pack';

  @override
  String ucPlanCarePackSummary(Object p0) {
    return 'Applies $p0 set-and-forget maintenance safeguard(s) via official TrueNAS APIs.';
  }

  @override
  String ucPlanCarePackStepTz(Object p0) {
    return 'Apply system timezone ($p0) & enforce HTTPS redirect';
  }

  @override
  String ucPlanCarePackStepNtp(Object p0) {
    return 'Add recommended NTP time server: $p0';
  }

  @override
  String ucPlanCarePackStepScrub(Object p0) {
    return 'Enable monthly data integrity Scrub (1st 02:00) for pool \"$p0\"';
  }

  @override
  String ucPlanCarePackStepTrim(Object p0) {
    return 'Enable Auto-TRIM for all-SSD pool \"$p0\"';
  }

  @override
  String get ucPlanCarePackStepSmartShort =>
      'Schedule weekly Sunday 02:00 Quick Disk Self-Test (SMART Short)';

  @override
  String get ucPlanCarePackStepSmartLong =>
      'Schedule monthly 15th 03:00 Deep Disk Self-Test (SMART Long)';

  @override
  String ucPlanUpdateTitle(Object p0) {
    return 'Apply Official TrueNAS Update ($p0)';
  }

  @override
  String get ucPlanUpdateSummary =>
      'Download and stage the official update directly via TrueNAS middleware without modifying any system partitions.';

  @override
  String get ucPlanUpdateStep =>
      'Download & stage official TrueNAS update package';

  @override
  String get ucPlanUpdateWarn =>
      'Active SMB transfers may briefly pause if you later choose to reboot into the new boot environment.';

  @override
  String ucPlanBulkUpgradeTitle(Object p0) {
    return 'Bulk Upgrade $p0 TrueNAS Apps';
  }

  @override
  String ucPlanBulkUpgradeSummary(Object p0) {
    return 'Sequentially upgrades $p0 via official TrueNAS 27.0+ app.upgrade_bulk job.';
  }

  @override
  String ucPlanBulkUpgradeStep(Object p0, Object p1) {
    return 'Upgrade $p0 application(s): $p1';
  }

  @override
  String ucPlanPoolScrubTitle(Object p0) {
    return 'Start Storage Pool Scrub ($p0)';
  }

  @override
  String ucPlanPoolScrubSummary(Object p0) {
    return 'Starts an online ZFS Scrub check on pool \"$p0\" to verify every data block checksum and heal silent bit-rot.';
  }

  @override
  String ucPlanPoolScrubStep(Object p0) {
    return 'Start online ZFS Scrub on pool \"$p0\"';
  }

  @override
  String get ucPlanPoolScrubWarn =>
      'Scrub runs safely in the background without taking shares offline, though disk activity may increase temporarily.';

  @override
  String ucPlanRebootTitle(Object p0) {
    return 'Reboot TrueNAS Server ($p0)';
  }

  @override
  String ucPlanRebootSummary(Object p0) {
    return 'Gracefully stops shares and Docker apps, flushes ZFS caches, and restarts \"$p0\".';
  }

  @override
  String get ucPlanRebootStep => 'Safely flush ZFS and reboot TrueNAS';

  @override
  String get ucPlanRebootWarn =>
      'All SMB file shares, apps, and active connections will drop for 1–3 minutes while TrueNAS restarts.';

  @override
  String ucPlanShutdownTitle(Object p0) {
    return 'Shut Down TrueNAS Server ($p0)';
  }

  @override
  String ucPlanShutdownSummary(Object p0) {
    return 'Gracefully stops all services and powers off \"$p0\". Physical access or Wake-on-LAN / IPMI will be required to turn it back on.';
  }

  @override
  String get ucPlanShutdownStep => 'Safely flush ZFS and power off TrueNAS';

  @override
  String get ucPlanShutdownWarn =>
      'Once powered off, PoolDeck cannot wake the NAS remotely unless you have IPMI / Wake-on-LAN.';

  @override
  String get wireAppStateRunning => 'RUNNING';

  @override
  String get wireAppStateStopped => 'STOPPED';

  @override
  String get wireAppStateDeploying => 'DEPLOYING';

  @override
  String get wireAppStateCrashed => 'CRASHED';

  @override
  String get wireDiskStatusOnline => 'ONLINE';

  @override
  String get wireDiskStatusDegraded => 'DEGRADED';

  @override
  String get wireDiskStatusFaulted => 'FAULTED';

  @override
  String get wireDiskStatusOffline => 'OFFLINE';

  @override
  String get wireDiskStatusRemoved => 'REMOVED';

  @override
  String get wireDiskStatusUnavail => 'UNAVAIL';

  @override
  String get wireUpsModeMaster => 'MASTER';

  @override
  String get wireUpsModeSlave => 'SLAVE';

  @override
  String get wireUpsModeOk => 'OK';

  @override
  String get wireJobStateWaiting => 'WAITING';

  @override
  String get wireJobStateRunning => 'RUNNING';

  @override
  String get wireJobStateSuccess => 'SUCCESS';

  @override
  String get wireJobStateFailed => 'FAILED';

  @override
  String get wireJobStateAborted => 'ABORTED';

  @override
  String wireJobDescSpaceReady(Object p0) {
    return 'Shared space \"$p0\" is ready to use!';
  }

  @override
  String wireJobDescGrantingAcl(Object p0, Object p1) {
    return 'Granting app service account (UID $p0) access to $p1...';
  }

  @override
  String wireJobDescCreatingDataset(Object p0) {
    return 'Creating dataset $p0';
  }

  @override
  String get wireJobDescApplyingPerms => 'Applying family permissions...';

  @override
  String wireJobDescPublishingSmb(Object p0) {
    return 'Publishing SMB share $p0';
  }

  @override
  String get wireJobDescEnablingSmb => 'Enabling SMB file sharing service...';

  @override
  String get wireJobDescConfigApplied => 'Requested configuration applied';

  @override
  String get wireJobDescConfiguringSnaps =>
      'Configuring daily Time-Machine snapshots...';

  @override
  String wireValPoolExists(Object p0) {
    return 'A storage pool named \"$p0\" already exists.';
  }

  @override
  String wireValMinDrives(Object p0, Object p1) {
    return '$p0 requires at least $p1 drive(s).';
  }

  @override
  String get wireValSelectAtLeast =>
      'Select enough unused drives to create this storage pool.';

  @override
  String get wireValBlockedProtectedAcl =>
      'Blocked automatic ACL mutation on Read-Only Protected dataset. Choose a writable space or mount read-only.';

  @override
  String get wireValContainerPathAbsolute =>
      'Container mount path must be an absolute path starting with \"/\" (e.g. /media) without \"..\".';

  @override
  String wireValDuplicateContainerMount(Object p0) {
    return 'Duplicate container mount path \"$p0\".';
  }

  @override
  String get wireClientHintTailscale =>
      'Install the official Tailscale app on your phone/computer and sign in to connect securely from anywhere.';

  @override
  String get wireClientHintZerotier =>
      'Authorize this NAS node in my.zerotier.com, then enter its ZeroTier IP as your PoolDeck remote address.';

  @override
  String get wireClientHintImmich =>
      'Install the official Immich mobile app and point it to http://<NAS-IP>:2283 for automatic photo backup.';

  @override
  String get wireClientHintJellyfin =>
      'Use Infuse, Swiftfin, Findroid, or the official Jellyfin client pointing to http://<NAS-IP>:8096.';

  @override
  String get wireClientHintSyncthing =>
      'Pair directly inside PoolDeck Off-Site Peer Backup or manage at http://<NAS-IP>:8384.';

  @override
  String get wireClientHintFilebrowser =>
      'Open http://<NAS-IP>:8085 in your browser and sign in with the generated admin password (save it securely).';

  @override
  String get wireClientHintQbittorrent =>
      'Open http://<NAS-IP>:30024 (or your chosen port); find the temporary password in Live Logs on first launch.';

  @override
  String get wireClientHintOpenlist =>
      'Open http://<NAS-IP>:5244 in your browser; view the initial admin password in Live Logs on first launch.';

  @override
  String wireScrubMonthly(Object p0, Object p1) {
    return 'Day $p0 at $p1';
  }

  @override
  String wireScrubDaily(Object p0) {
    return 'Daily at $p0';
  }

  @override
  String wireScrubWeekly(Object p0, Object p1) {
    return 'Every $p0 at $p1';
  }

  @override
  String get weekdaySun => 'Sun';

  @override
  String get weekdayMon => 'Mon';

  @override
  String get weekdayTue => 'Tue';

  @override
  String get weekdayWed => 'Wed';

  @override
  String get weekdayThu => 'Thu';

  @override
  String get weekdayFri => 'Fri';

  @override
  String get weekdaySat => 'Sat';

  @override
  String get vdevFriendlyMirror => 'MIRROR';

  @override
  String get vdevFriendlyRaidz1 => 'RAIDZ1';

  @override
  String get vdevFriendlyRaidz2 => 'RAIDZ2';

  @override
  String get vdevFriendlyStripe => 'STRIPE';

  @override
  String get familyCardDefaultUserHint => 'your family account';

  @override
  String familyCardHeaderShare(Object p0) {
    return '📁 Shared Folder: $p0';
  }

  @override
  String familyCardHeaderAccount(Object p0) {
    return '👤 Account: $p0';
  }

  @override
  String get familyCardSectionLan => '🏠 On Home Wi-Fi:';

  @override
  String familyCardLineWinLan(Object p0) {
    return '• Windows File Explorer address bar: $p0';
  }

  @override
  String familyCardLineMacLan(Object p0) {
    return '• macOS Finder (⌘+K Connect to Server): $p0';
  }

  @override
  String familyCardLineIosLan(Object p0) {
    return '• iPhone / iPad Files app → Connect to Server → $p0';
  }

  @override
  String familyCardLineAndroidLan(Object p0, Object p1) {
    return '• Android (Files / CX File Explorer / Solid Explorer): LAN SMB → Host $p0, Share $p1';
  }

  @override
  String get familyCardSectionRemote => '🌍 Over Encrypted Mesh VPN:';

  @override
  String familyCardLineWinRemote(Object p0) {
    return '• Windows: $p0';
  }

  @override
  String familyCardLineMacRemote(Object p0) {
    return '• macOS / iOS: $p0';
  }

  @override
  String familyCardLineAndroidRemote(Object p0, Object p1) {
    return '• Android SMB Host: $p0 / $p1';
  }

  @override
  String get appOsKeychainIsUnavailableUnlock =>
      'OS Keychain is unavailable. Unlock your system keychain and retry.';

  @override
  String get appAuthenticateToUnlockPooldeck =>
      'Authenticate to unlock PoolDeck';

  @override
  String get appAuthenticationFailedPleaseTryAgain =>
      'Authentication failed. Please try again.';

  @override
  String get appPooldeckIsLocked => 'PoolDeck is Locked';

  @override
  String get appOsKeychainIsUnavailablePooldeck =>
      'OS Keychain is unavailable. PoolDeck stays locked to protect stored credentials. Unlock your keychain and retry.';

  @override
  String get appBiometricLockIsEnabledAuthenticate =>
      'Biometric lock is enabled. Authenticate to access saved TrueNAS credentials and controls.';

  @override
  String get appRetryKeychain => 'Retry Keychain';

  @override
  String get appUnlockWithBiometrics => 'Unlock with Biometrics';

  @override
  String get acctShowBuiltInAccounts => 'Show Built-in Accounts';

  @override
  String get acctManageFamilyMemberAccountsFor =>
      'Manage family member accounts for shared folders';

  @override
  String get acctRefresh => 'Refresh';

  @override
  String get acctAddFamilyMember => 'Add Family Member';

  @override
  String get acctAddGroup => 'Add Group';

  @override
  String get acctLocalUsers => 'Local Users';

  @override
  String get acctFamilyMemberAccounts => 'Family Member Accounts';

  @override
  String acctAccountsEditEmailSshPublic(String p0) {
    return '$p0 accounts (edit email, SSH public key, shell & groups)';
  }

  @override
  String acctMemberSEditPasswordEmail(String p0) {
    return '$p0 member(s) (edit password, email, or lock access)';
  }

  @override
  String get acctLocalGroups => 'Local Groups';

  @override
  String acctGroupsSupportsCustomGidFor(String p0) {
    return '$p0 groups (supports custom GID for Docker PGID)';
  }

  @override
  String get acctNoCustomGroupsYet => 'No custom groups yet.';

  @override
  String acctUpdatedPasswordFor(String p0) {
    return 'Updated password for \"$p0\"';
  }

  @override
  String acctDeletedAccount(String p0) {
    return 'Deleted account \"$p0\"';
  }

  @override
  String get acctAdmin => 'Admin';

  @override
  String get acctMember => 'Member';

  @override
  String get acctLocal => 'Local';

  @override
  String get acctSshKeyOk => 'SSH Key OK';

  @override
  String get acctLocked => 'Locked';

  @override
  String get acctSharedFoldersEnabled => 'Shared folders enabled';

  @override
  String get acctSharingOff => 'Sharing off';

  @override
  String get acctEditProfileSshKey => 'Edit Profile & SSH Key';

  @override
  String get acctEditMember => 'Edit Member';

  @override
  String get acctResetPassword => 'Reset Password';

  @override
  String get acctDelete => 'Delete';

  @override
  String get acctEdit => 'Edit';

  @override
  String get acctGroupDeleted => 'Group deleted';

  @override
  String acctUserUpdated(String p0) {
    return 'User \"$p0\" updated';
  }

  @override
  String acctEditUser(String p0) {
    return 'Edit User \"$p0\"';
  }

  @override
  String get acctFullName => 'Full Name';

  @override
  String get acctEmailForSystemAlerts => 'Email (for system alerts)';

  @override
  String get acctSshPublicKey => 'SSH Public Key';

  @override
  String get acctAllowsPasswordlessSshLoginAnd =>
      'Allows passwordless SSH login and satisfies the SSH Anti-Lockout Guard.';

  @override
  String get acctLoginShell => 'Login Shell';

  @override
  String get acctResetPasswordLeaveBlankTo =>
      'Reset Password (leave blank to keep)';

  @override
  String get acctSmbAuthentication => 'SMB Authentication';

  @override
  String get acctAllowSharedFolderAccess => 'Allow Shared Folder Access';

  @override
  String get acctLockAccount => 'Lock Account';

  @override
  String get acctPauseMemberAccess => 'Pause Member Access';

  @override
  String get acctAuxiliaryGroups => 'Auxiliary Groups';

  @override
  String get acctReviewSave => 'Review & Save';

  @override
  String get acctGroupSaved => 'Group saved';

  @override
  String acctEditGroup(String p0) {
    return 'Edit Group \"$p0\"';
  }

  @override
  String get acctNewLocalGroup => 'New Local Group';

  @override
  String get acctGroupName => 'Group Name';

  @override
  String get acctEGMediaDocker => 'e.g. media / docker';

  @override
  String get acctCustomGidOptional => 'Custom GID (optional)';

  @override
  String get acctSambaAuthenticationSmbGroup =>
      'Samba Authentication (SMB Group)';

  @override
  String get acctGroupMembers => 'Group Members';

  @override
  String get acctNewPasswordMin4Chars => 'New Password (min 4 chars)';

  @override
  String get acctConfirmNewPassword => 'Confirm New Password';

  @override
  String get acctMinimum4Characters => 'Minimum 4 characters';

  @override
  String get acctPasswordsDoNotMatch => 'Passwords do not match';

  @override
  String get acctPreview => 'Preview';

  @override
  String get uiStorage => 'Storage';

  @override
  String get uiShares => 'Shares';

  @override
  String get uiApps => 'Apps';

  @override
  String get uiVirtualization => 'Virtualization';

  @override
  String get uiSystem => 'System';

  @override
  String get uiPreferences => 'Preferences';

  @override
  String get appHubSyncOfficialTruenasCatalog =>
      'Sync Official TrueNAS Catalog';

  @override
  String get appHubApps => 'Apps';

  @override
  String get appHubCurated => 'Curated';

  @override
  String get appHubMarket => 'Market';

  @override
  String get appHubVms => 'VMs';

  @override
  String get appHubImportCompose => 'Import Compose';

  @override
  String get appHubStores => 'Stores';

  @override
  String appHubMyApps(String p0) {
    return 'My Apps ($p0)';
  }

  @override
  String get appHubMarketplace => 'Marketplace';

  @override
  String get appHubAppStores => 'App Stores';

  @override
  String get appHubExploreCuratedScenarios => 'Explore Curated Scenarios';

  @override
  String get appHubBrowseMarketplace => 'Browse Marketplace';

  @override
  String appHubBulkUpgradedAppS(String p0) {
    return 'Bulk upgraded $p0 app(s).';
  }

  @override
  String appHubAppUpdateSReadySequential(String p0) {
    return '$p0 app update(s) ready (sequential bulk upgrade)';
  }

  @override
  String appHubUpgradeAll(String p0) {
    return 'Upgrade All ($p0)';
  }

  @override
  String appHubSearchAppsOrPorts(String p0) {
    return 'Search apps or ports ($p0)…';
  }

  @override
  String get appHubCollapse => 'Collapse';

  @override
  String get appHubExpand => 'Expand';

  @override
  String appHubAll(String p0) {
    return 'All ($p0)';
  }

  @override
  String appHubRunning(String p0) {
    return 'Running ($p0)';
  }

  @override
  String appHubStopped(String p0) {
    return 'Stopped ($p0)';
  }

  @override
  String appHubUpdates(String p0) {
    return 'Updates ($p0)';
  }

  @override
  String get appHubNoInstalledAppsMatchThe =>
      'No installed apps match the filter';

  @override
  String get appHubInstalled => 'Installed';

  @override
  String get appHubRunningComposeInstance => 'Running: Compose Instance';

  @override
  String get appHubOfficialTruenasCatalog => 'Official TrueNAS Catalog';

  @override
  String get appHubCuratedCompose => 'Curated Compose';

  @override
  String get appHubManage => 'Manage';

  @override
  String get appHubMore => 'More';

  @override
  String get appHubInstallNewInstance => 'Install New Instance';

  @override
  String get appHubAllScenarios => 'All Scenarios';

  @override
  String get appHubTruenasOfficial => 'TrueNAS Official';

  @override
  String get appHubOneClickAdaptedInstall => 'One-click adapted install';

  @override
  String get appHubInstall => 'Install';

  @override
  String get appHubAdaptInstall => 'Adapt & Install';

  @override
  String get appHubSearchOfficialTruenasSubscribedCommunity =>
      'Search Official TrueNAS & subscribed community apps…';

  @override
  String get appHubSyncOfficialCatalog => 'Sync Official Catalog';

  @override
  String get appHubAllSources => 'All Sources';

  @override
  String get appHubAddStore => 'Add Store';

  @override
  String get appHubAllCategories => 'All Categories';

  @override
  String appHubFailedToLoadCatalog(String p0) {
    return 'Failed to load catalog: $p0';
  }

  @override
  String get appHubTruenasOfficialCatalogIsEmpty =>
      'TrueNAS official catalog is empty (not synced on the NAS yet) and Read-Only mode cannot trigger a catalog sync. Your deployed Custom Compose apps remain visible in \"My Apps\".';

  @override
  String get appHubOfficialCatalogIsCurrentlyEmpty =>
      'Official catalog is currently empty (TrueNAS may not have synced yet or is offline).';

  @override
  String get appHubNoMatchingAppsFoundTry =>
      'No matching apps found. Try another keyword.';

  @override
  String get appHubManageCommunityStores => 'Manage Community Stores';

  @override
  String appHubShowMoreRemaining(String p0) {
    return 'Show More ($p0 remaining)';
  }

  @override
  String get appWizConfigureEncryptedRemoteAccessFor =>
      'Configure encrypted remote access for automatic LAN/Remote failover (Tailscale, ZeroTier, WireGuard, or custom domain).';

  @override
  String get appWizBrowseMeshVpns => 'Browse Mesh VPNs';

  @override
  String get appWizBindRemoteAddress => 'Bind Remote Address';

  @override
  String get appWizDismiss => 'Dismiss';

  @override
  String get appWizRemoteEndpointCleared => 'Remote endpoint cleared';

  @override
  String get appWizRemoteEndpointSavedForAutomatic =>
      'Remote endpoint saved for automatic encrypted failover.';

  @override
  String get appWizBindRemoteAccessEndpoint => 'Bind Remote Access Endpoint';

  @override
  String get appWizWorksWithTailscaleZerotierWireguard =>
      'Works with Tailscale, ZeroTier, WireGuard, DDNS, or reverse proxies — vendor-neutral';

  @override
  String get appWizSaveEndpoint => 'Save Endpoint';

  @override
  String get appWizRemoteHostnameOrVpnIp =>
      'Remote Hostname or VPN IP (empty to clear)';

  @override
  String get appWizEG1008842 => 'e.g. 100.88.42.10 or nas.example.com:8443';

  @override
  String get appWizLeaveBlankToRemoveThe =>
      'Leave blank to remove the remote endpoint. To deploy a mesh VPN on TrueNAS, pick Tailscale or ZeroTier under Curated → Remote Access.';

  @override
  String appWizInstalledSuccessfully(String p0, String p1) {
    return '$p0 (\"$p1\") Installed Successfully!';
  }

  @override
  String get appWizOpenAppNow => 'Open App Now';

  @override
  String get appWizCopiedAppUrl => 'Copied app URL';

  @override
  String get appWizCopyUrl => 'Copy URL';

  @override
  String get appWizGeneratedInitialCredentialsShownOnce =>
      'Generated Initial Credentials (shown once — save safely):';

  @override
  String get appWizCopy => 'Copy';

  @override
  String appWizCopied(String p0) {
    return 'Copied $p0';
  }

  @override
  String get appWizNoRollbackVersionsAvailableFor =>
      'No rollback versions available for this app.';

  @override
  String appWizSelectRollbackVersion(String p0) {
    return 'Select Rollback Version ($p0)';
  }

  @override
  String appWizImagesAreAlreadyUpTo(String p0) {
    return '\"$p0\" images are already up to date.';
  }

  @override
  String get appWizUpdateReady => 'Update ready';

  @override
  String appWizPort(String p0) {
    return 'Port $p0';
  }

  @override
  String get appWizCompose => 'Compose';

  @override
  String get appWizOfficial => 'Official';

  @override
  String get appWizRestart => 'Restart';

  @override
  String get appWizUpgrade => 'Upgrade';

  @override
  String get appWizLiveLogs => 'Live Logs';

  @override
  String get appWizConfig => 'Config';

  @override
  String get appWizEditYaml => 'Edit YAML';

  @override
  String get appWizRollback => 'Rollback';

  @override
  String get appWizToCustom => 'To Custom';

  @override
  String get appWizCheckImages => 'Check Images';

  @override
  String get appWizOnlyHttpAndHttpsUrls =>
      'Only http:// and https:// URLs are allowed.';

  @override
  String get appWizSaveUrl => 'Save URL';

  @override
  String get appWizBlockedAutomaticAclMutationOn =>
      'Blocked automatic ACL mutation on Read-Only Protected dataset. Pick a writable space instead.';

  @override
  String appWizImage(String p0) {
    return 'Image: $p0';
  }

  @override
  String get appWizEnableGpuHardwareAccelerationOpenvino =>
      'Enable GPU Hardware Acceleration (OpenVINO ML + /dev/dri)';

  @override
  String get appWizEnterAValidTailscaleMagicdns =>
      'Enter a valid Tailscale MagicDNS hostname or 100.x IP.';

  @override
  String appWizReachableMs(String p0, String p1, String p2) {
    return 'Reachable: $p0:$p1 ($p2 ms)';
  }

  @override
  String appWizCouldNotReachVerifyTailscale(String p0, String p1) {
    return 'Could not reach $p0:$p1: verify Tailscale is active on this device and NAS.';
  }

  @override
  String get appWiz1DeployOnNas => '1. Deploy on NAS';

  @override
  String get appWiz2BindRemoteAddress => '2. Bind Remote Address';

  @override
  String get appWizGenerateAReusableAuthKey =>
      'Generate a Reusable Auth Key (a revocable join key for your NAS) in the Tailscale console, paste it below, and deploy.';

  @override
  String get appWizOpenTailscaleKeysConsole => 'Open Tailscale Keys Console';

  @override
  String get appWizPasteTheTskeyAuthKey =>
      'Paste the tskey-auth-... key generated with Reusable enabled.';

  @override
  String get appWizDisplayHostnameForThisNas =>
      'Display hostname for this NAS inside your Tailscale network.';

  @override
  String get appWizOptionalRouteMobileLaptopTraffic =>
      'Optional: route mobile/laptop traffic through your home NAS when away.';

  @override
  String get appWizEnterTheNasMagicdnsName =>
      'Enter the NAS MagicDNS name (e.g. truenas.tailxxxx.ts.net) or 100.x IP from Tailscale. PoolDeck will automatically fail over to it away from home.';

  @override
  String get appWizNextBindAddress => 'Next: Bind Address';

  @override
  String get appWizBack => 'Back';

  @override
  String get appWizTest => 'Test';

  @override
  String get appWizNoteUsingPlaintextLanHttp =>
      'Note: Using plaintext LAN HTTP for Syncthing GUI. Enable HTTPS (TOFU) above if TLS is enabled in Syncthing.';

  @override
  String get appWizSharedFolderId => 'Shared Folder ID: ';

  @override
  String get appWizCustomSharedFolderIdMust =>
      'Custom Shared Folder ID (must match peer)';

  @override
  String get cmpEnterValidComposeYamlFirst => 'Enter valid Compose YAML first.';

  @override
  String get cmpHighRiskPermissionsDetectedTick =>
      'High-risk permissions detected. Tick the risk acknowledgement checkbox first.';

  @override
  String get cmpAdaptedForTruenasAndDeployed =>
      'Adapted for TrueNAS and deployed. Open Live Logs to monitor startup.';

  @override
  String cmpAdaptInstall(String p0) {
    return 'Adapt & Install: $p0';
  }

  @override
  String get cmpImportDockerCompose => 'Import Docker Compose';

  @override
  String get cmpPasteAnyStandardDockerCompose =>
      'Paste any standard docker-compose.yml (including CasaOS / LinuxServer x-casaos manifests). PoolDeck automatically runs 4 TrueNAS adaptation & security lint rules.';

  @override
  String get cmpAnalyzeAdapt => 'Analyze & Adapt';

  @override
  String cmpDetectedDockerComposeIncludeExternal(String p0) {
    return 'Detected Docker Compose include ($p0 external file(s)): include directives are preserved verbatim; services inside external files are managed at those host paths.';
  }

  @override
  String get cmpStoragePathAdaptation => 'Storage Path Adaptation';

  @override
  String cmpDockerNamedVolume(String p0) {
    return 'Docker Named Volume ($p0)';
  }

  @override
  String get cmpBindToPooldeckSharedSpace =>
      'Bind to PoolDeck Shared Space (/mnt/...)';

  @override
  String get cmpKeepOriginalMntPath => 'Keep original /mnt/ path';

  @override
  String get cmpTargetSharedSpace => 'Target Shared Space';

  @override
  String get cmpPortCollisionCheck => 'Port Collision Check';

  @override
  String cmpOriginalPortIsPrivileged1024(String p0, String p1) {
    return 'Original port $p0 is privileged (<1024) or collided with an app/TrueNAS reserved port; suggested free port $p1';
  }

  @override
  String get cmpSwitchToTruenasApps568 =>
      'Switch to TrueNAS apps (568:568) & grant mount ACL';

  @override
  String get cmpSecurityLinterReport => 'Security Linter Report';

  @override
  String get cmpIUnderstandTheseHighRisk =>
      'I understand these high-risk permissions and trust this image source';

  @override
  String cmpNoticeUnresolvedPlaceholderVariables(String p0) {
    return 'Notice: Unresolved placeholder variables ($p0)';
  }

  @override
  String cmpThisTemplateReferencesVariablesWithout(String p0) {
    return 'This template references variables without defaults: $p0. TrueNAS will expand them to empty strings unless you fill them in the Final YAML below before deploying.';
  }

  @override
  String get cmpOpenFinalYamlToFill => 'Open Final YAML to Fill';

  @override
  String get cmpInspectEditFinalTruenasYaml =>
      'Inspect / Edit Final TrueNAS YAML';

  @override
  String get cmpPreviewDeploy => 'Preview & Deploy';

  @override
  String get vaultReadOnly => 'Read-Only';

  @override
  String get vaultAuthenticateToUnlockFullManagement =>
      'Authenticate to unlock Full Management for TrueNAS';

  @override
  String get vaultBiometricAuthenticationFailedStayingIn =>
      'Biometric authentication failed. Staying in Read-Only Mode.';

  @override
  String get vaultServerEnforcedReadOnlySession =>
      'Server-enforced Read-Only session requires re-authenticating to unlock Full Management.';

  @override
  String vaultSavedOfficialBackupSha256(
    String p0,
    String p1,
    String p2,
    String p3,
  ) {
    return 'Saved official backup \"$p0\" ($p1$p2, SHA-256: $p3…)';
  }

  @override
  String get vaultAuthenticateToExportATruenas =>
      'Authenticate to export a TrueNAS config backup containing keys';

  @override
  String get vaultBiometricAuthenticationFailedExportCancel =>
      'Biometric authentication failed. Export cancelled.';

  @override
  String vaultExportedViaSystemFilePicker(String p0) {
    return 'Exported \"$p0\" via system file picker.';
  }

  @override
  String get vaultExportBackup => 'Export Backup';

  @override
  String vaultExportedOfficialBackupTo(String p0) {
    return 'Exported official backup to: $p0';
  }

  @override
  String vaultUploadedToTruenasSystemWill(String p0) {
    return 'Uploaded \"$p0\" to TrueNAS; system will reboot to apply config';
  }

  @override
  String vaultSubmittedOfficialConfigUploadRestore(String p0) {
    return 'Submitted official config.upload restore for \"$p0\"; TrueNAS is rebooting.';
  }

  @override
  String get vaultSelectConfigArchive => 'Select Config Archive';

  @override
  String get vaultConfigArchiveExceeds50Mb =>
      'Config archive exceeds 50 MB limit.';

  @override
  String get vaultRestoreTruenasConfigFromFile =>
      'Restore TrueNAS Config from File (.tar / .db)';

  @override
  String get vaultLocalConfigArchivePath => 'Local Config Archive Path';

  @override
  String get vaultContinue => 'Continue';

  @override
  String vaultConfigBackupFileNotFound(String p0) {
    return 'Config backup file not found: $p0';
  }

  @override
  String get vaultDeleteLocalBackup => 'Delete Local Backup?';

  @override
  String vaultPermanentlyDeleteFromYourLocal(String p0) {
    return 'Permanently delete \"$p0\" from your local vault? Your running TrueNAS configuration is unaffected.';
  }

  @override
  String get vaultDelete => 'Delete';

  @override
  String vaultDeletedLocalBackup(String p0) {
    return 'Deleted local backup \"$p0\".';
  }

  @override
  String vaultCapturedDeclarativeAuditSnapshotPools(
    String p0,
    String p1,
    String p2,
  ) {
    return 'Captured declarative audit snapshot ($p0 pools, $p1 spaces, $p2 apps).';
  }

  @override
  String get vaultAes256Gcm => 'AES-256-GCM';

  @override
  String get vaultUnencryptedDb => 'Unencrypted DB';

  @override
  String get vaultNote => 'Note';

  @override
  String get vaultEditNote => 'Edit note';

  @override
  String get vaultRestoreThisBackupConfigUpload =>
      'Restore this backup (config.upload)';

  @override
  String get vaultExportToFile => 'Export to file';

  @override
  String get vaultDeleteBackup => 'Delete backup';

  @override
  String get vaultNoteThisBacksUpTruenas =>
      'Note: This backs up TrueNAS OS settings & accounts (a few MB), not your photos/files. Use \"Storage -> Backup / Data Protection\" for file backups.';

  @override
  String get vaultBackUpYourPoolsShared =>
      'Back up your pools, Shared Spaces, family accounts, and settings in one click using the official TrueNAS backup format. Restore cleanly on any fresh TrueNAS install.';

  @override
  String get vaultAlsoBackUpSavedCredentials =>
      'Also back up saved credentials & encrypted pool keys (recommended)';

  @override
  String get vaultOsKeychainIsUnavailableVolatile =>
      'OS Keychain is unavailable (volatile session): encrypted secret backups are blocked so you never create an archive that cannot be decrypted after restart. Restore your OS Keychain or use Direct Save to File.';

  @override
  String get vaultContainsPasswordSecretseedZfsPool =>
      'Contains password secretseed & ZFS pool keys: automatically encrypted at rest with Keychain-backed AES-256-GCM (PDV2, 0600 .tar.pdenc). Use \"Export to file\" below to decrypt into a native TrueNAS .tar archive for cross-device recovery.';

  @override
  String get vaultThisBackupIncludesSensitiveKeys =>
      'This backup includes sensitive keys and is automatically encrypted on this device. Tip: to recover even if this computer is replaced, click \"Export to file\" below to save a decrypted archive onto an offline USB drive.';

  @override
  String get vaultClientReadOnlyInspectionMode =>
      'Client Read-Only Inspection Mode is active: tap the Read-Only badge in the top bar to unlock Full Management before downloading official config archives.';

  @override
  String get vaultRestoreFromLocalFileDb =>
      'Restore from Local File (.db / .tar)';

  @override
  String get vaultHomeSafetyCheckConfigHistory =>
      'Home Safety Check & Config History';

  @override
  String get vaultSaveConfigCheckpoint => 'Save Config Checkpoint';

  @override
  String get vaultChangeHistory => 'Change History';

  @override
  String vaultApps(String p0) {
    return 'Apps $p0';
  }

  @override
  String vaultVms(String p0) {
    return 'VMs $p0';
  }

  @override
  String vaultNics(String p0) {
    return 'NICs $p0';
  }

  @override
  String vaultCron(String p0) {
    return 'Cron $p0';
  }

  @override
  String vaultScripts(String p0) {
    return 'Scripts $p0';
  }

  @override
  String get vaultSaveAConfigCheckpointFirst =>
      'Save a config checkpoint first to compare changes across pools, spaces, VMs, NICs, cron jobs, scripts, and custom apps over time.';

  @override
  String get vaultReviewOnly => 'Review Only';

  @override
  String vaultIgnored(String p0) {
    return 'Ignored ($p0)';
  }

  @override
  String get vaultDeepScan => 'Deep scan…';

  @override
  String get vaultCollapseAll => 'Collapse All';

  @override
  String get vaultExpandAll => 'Expand All';

  @override
  String get vaultRescanDeepAuditChecks => 'Rescan deep audit checks';

  @override
  String get vaultNoItemsRequiringAttentionUnder =>
      'No items requiring attention under the current filter!';

  @override
  String vaultPassedToReview(String p0, String p1, String p2) {
    return '$p0/$p1 passed • $p2 to review';
  }

  @override
  String vaultAllChecksPassed(String p0) {
    return 'All $p0 checks passed';
  }

  @override
  String get vaultAdded => 'ADDED';

  @override
  String get vaultRemoved => 'REMOVED';

  @override
  String get vaultChanged => 'CHANGED';

  @override
  String get vaultReview => 'REVIEW';

  @override
  String get vaultOk => 'OK';

  @override
  String vaultCurrent(String p0) {
    return 'Current: $p0';
  }

  @override
  String vaultAndMore(String p0) {
    return '…and $p0 more';
  }

  @override
  String vaultBeforeTarget(String p0) {
    return 'Before / Target: $p0';
  }

  @override
  String get vaultUnignore => 'Unignore';

  @override
  String get vaultIgnore => 'Ignore';

  @override
  String get vaultOpenTruenasPage => 'Open TrueNAS Page';

  @override
  String get vaultExportOfficialConfigBackup => 'Export Official Config Backup';

  @override
  String get vaultSecurityNoticeTheExportedTar =>
      'Security notice: The exported .tar file will be decrypted to the native TrueNAS archive format (containing secretseed & pool keys). Store it offline safely.';

  @override
  String get vaultDestinationPath => 'Destination Path';

  @override
  String get vaultDecryptExport => 'Decrypt & Export';

  @override
  String get vaultTargetItem => 'Target Item';

  @override
  String get connApiKey => 'API Key';

  @override
  String get connKeychainPassword => 'Keychain password';

  @override
  String get connSessionPassword => 'Session password';

  @override
  String connConnectTo(String p0) {
    return 'Connect to $p0';
  }

  @override
  String get connAddTruenasServer => 'Add TrueNAS Server';

  @override
  String get connConnectDirectlyToTruenasWith =>
      'Connect directly to TrueNAS with your choice of credential storage';

  @override
  String get connHighRiskPlaintextCredentialTransmission =>
      'High Risk: Plaintext Credential Transmission';

  @override
  String connTargetIsOutsidePrivateLan(String p0) {
    return 'Target \"$p0\" is outside private LAN/Tailscale ranges and HTTPS/WSS is disabled. Your password or API key would be sent in plaintext.';
  }

  @override
  String get connIConfirmThisHostRuns =>
      'I confirm this host runs over a trusted private tunnel and accept the risk';

  @override
  String get connContinuePlaintext => 'Continue Plaintext';

  @override
  String get connSwitchToWss => 'Switch to WSS';

  @override
  String get connTapToScanLocalLan => 'Tap to scan local LAN';

  @override
  String connFoundDeviceS(String p0) {
    return 'Found $p0 device(s)';
  }

  @override
  String get connFullAdmin => 'Full Admin';

  @override
  String get connHttpsEncryptedByDefaultExpand =>
      'HTTPS encrypted by default · Expand for Remote URL or HTTP';

  @override
  String get connRemoteAddressOptionalVpnIp =>
      'Remote Address (Optional — VPN IP / Domain / DDNS)';

  @override
  String get connEG100XX => 'e.g. 100.x.x.x or nas.example.com:8443';

  @override
  String get connCredentialPersistence => 'Credential Persistence';

  @override
  String get connHideDetails => 'Hide details';

  @override
  String get connCompare => 'Compare';

  @override
  String get connDeviceKeyRec => 'Device Key (Rec.)';

  @override
  String get connSavePassword => 'Save Password';

  @override
  String get connSessionOnly => 'Session Only';

  @override
  String get connIssueDeviceApiKeyRecommended =>
      'Issue Device API Key (Recommended)';

  @override
  String get connFullAdminOnlyReadOnly =>
      'Full Admin only (Read-Only never mints keys).';

  @override
  String get connMintsARevocableDeviceKey =>
      'Mints a revocable device key in OS Keychain without storing password.';

  @override
  String get connSavePasswordInOsKeychain => 'Save Password in OS Keychain';

  @override
  String get connOsKeychainUnavailable => 'OS Keychain unavailable.';

  @override
  String get connEncryptedInOsKeychainWithout =>
      'Encrypted in OS Keychain without minting an API key.';

  @override
  String get connThisSessionOnlyDoNot => 'This Session Only (Do Not Save)';

  @override
  String get connKeptInMemoryForBackground =>
      'Kept in memory for background resume and cleared on exit.';

  @override
  String get connActivePolicyPasswordEncryptedIn =>
      'Active policy: password encrypted in OS Keychain (no API key).';

  @override
  String get connActivePolicyInMemorySession =>
      'Active policy: in-memory session only (no API key, cleared on exit).';

  @override
  String get connRememberThisApiKeyIn => 'Remember this API key in OS Keychain';

  @override
  String get connOsKeychainUnavailableSessionOnly =>
      'OS Keychain unavailable — session-only';

  @override
  String get connSavedSecurelyFor1Tap => 'Saved securely for 1-tap reconnect';

  @override
  String get connVolatileSessionOnlyWipedOn =>
      'Volatile session-only — wiped on exit';

  @override
  String connSignInTo(String p0) {
    return 'Sign in to $p0';
  }

  @override
  String get connUsername => 'Username';

  @override
  String get connConnect => 'Connect';

  @override
  String get connLanAddressCannotBeEmpty => 'LAN address cannot be empty.';

  @override
  String get connInvalidLanAddressEnterAn =>
      'Invalid LAN address. Enter an IP, hostname, or host:port.';

  @override
  String get connInvalidRemoteAddressCheckThe =>
      'Invalid remote address. Check the host/port or leave empty.';

  @override
  String get connEnterTheNewPasswordTo => 'Enter the new password to save.';

  @override
  String get connEnterTheNewApiKey => 'Enter the new API key to save.';

  @override
  String get connEditTruenasServer => 'Edit TrueNAS Server';

  @override
  String get connSaveReconnect => 'Save & Reconnect';

  @override
  String get connSave => 'Save';

  @override
  String get connDisplayName => 'Display Name';

  @override
  String get connEGHomeTruenas => 'e.g. Home TrueNAS';

  @override
  String get connLanAddressHostOrHost => 'LAN Address (host or host:port)';

  @override
  String get connOptionalRemoteAddressClearTo =>
      'Optional Remote Address (clear to remove)';

  @override
  String get connUseEncryptedTlsHttpsWss => 'Use Encrypted TLS (HTTPS / WSS)';

  @override
  String get connAndroidEnforcesEncryptedWssTofu =>
      'Android enforces encrypted WSS + TOFU pinning.';

  @override
  String get connStartInReadOnlyMode => 'Start in Read-Only Mode by default';

  @override
  String get connLocksWriteRpcsOnConnect =>
      'Locks write RPCs on connect until you explicitly unlock Full Management.';

  @override
  String connStoredCredentialsCurrent(String p0) {
    return 'Stored Credentials (Current: $p0)';
  }

  @override
  String get connKeepExistingStoredCredentials =>
      'Keep existing stored credentials';

  @override
  String get connSaveANewPasswordTo => 'Save a new password to OS Keychain';

  @override
  String get connReplaceWithANewApi =>
      'Replace with a new API Key (OS Keychain)';

  @override
  String get connClearSavedCredentialsSessionOnly =>
      'Clear saved credentials (session-only)';

  @override
  String get connNewPasswordOsKeychain => 'New Password (OS Keychain)';

  @override
  String get connNewApiKeyEG => 'New API Key (e.g. 1-xxxx...)';

  @override
  String get connNoteNameAndRemoteFailover =>
      'Note: Name and remote failover address apply immediately; LAN address, port, TLS, or credential changes take effect after reconnecting.';

  @override
  String uiLiveLogs(String p0) {
    return '$p0 Live Logs';
  }

  @override
  String get uiNoActiveContainerInstancesDetected =>
      'No active container instances detected (ensure the app is running).';

  @override
  String get uiContainerInstance => 'Container Instance';

  @override
  String get uiFilterLogLines => 'Filter log lines...';

  @override
  String get uiPauseAutoScroll => 'Pause auto-scroll';

  @override
  String get uiResumeAutoScroll => 'Resume auto-scroll';

  @override
  String get uiClearView => 'Clear view';

  @override
  String get uiCopyVisibleLogs => 'Copy visible logs';

  @override
  String uiCopiedLogLines(String p0) {
    return 'Copied $p0 log lines';
  }

  @override
  String get uiWaitingForContainerLogStream =>
      'Waiting for container log stream...';

  @override
  String get uiOpenInTruenas => 'Open in TrueNAS';

  @override
  String get uiClose => 'Close';

  @override
  String get devOpsDisconnectFromNas => 'Disconnect from NAS';

  @override
  String devOpsDisconnectFrom(String p0) {
    return 'Disconnect from \"$p0\"?';
  }

  @override
  String get devOpsAlsoRevokeThisDeviceApi =>
      'Also revoke this device API key on TrueNAS';

  @override
  String get devOpsYouWillNeedToRe =>
      'You will need to re-enter your password or API key next time.';

  @override
  String get devOpsDisconnect => 'Disconnect';

  @override
  String get devOpsAuthenticateToShutDownTruenas =>
      'Authenticate to shut down TrueNAS';

  @override
  String get devOpsAuthenticateToRebootTruenas =>
      'Authenticate to reboot TrueNAS';

  @override
  String devOpsGracefulShutdownCommandSentTo(String p0) {
    return 'Graceful shutdown command sent to $p0.';
  }

  @override
  String devOpsGracefulRebootCommandSentTo(String p0) {
    return 'Graceful reboot command sent to $p0. Reconnect in 1–3 minutes.';
  }

  @override
  String get devOpsAuthenticateToManageSavedServers =>
      'Authenticate to manage saved servers and trusted certificates';

  @override
  String get devOpsSavedServersTrustedTlsCertificates =>
      'Saved Servers & Trusted TLS Certificates (TOFU)';

  @override
  String get devOpsSavedServersTrustedCertificates =>
      'Saved Servers & Trusted Certificates';

  @override
  String get devOpsManageLocallySavedNasProfiles =>
      'Manage locally saved NAS profiles and pinned SHA-256 certificate fingerprints';

  @override
  String devOpsSavedNasServerProfiles(String p0) {
    return 'Saved NAS Server Profiles ($p0)';
  }

  @override
  String get devOpsNoSavedServerProfilesYet => 'No saved server profiles yet.';

  @override
  String get devOpsRemote => 'Remote';

  @override
  String get devOpsEditServerProfile => 'Edit server profile';

  @override
  String get devOpsDeleteProfileKeys => 'Delete profile & keys';

  @override
  String devOpsPinnedTlsCertificateFingerprintsTofu(String p0) {
    return 'Pinned TLS Certificate Fingerprints (TOFU: $p0)';
  }

  @override
  String devOpsTrustedServerCertificateFingerprints(String p0) {
    return 'Trusted Server Certificate Fingerprints ($p0)';
  }

  @override
  String get devOpsNoTrustedServerCertificateFingerprints =>
      'No trusted server certificate fingerprints stored.';

  @override
  String get devOpsCopyFingerprint => 'Copy fingerprint';

  @override
  String get devOpsForgetCertificatePin => 'Forget certificate pin';

  @override
  String extStSyncedAppsCachedLocallyFor(String p0, String p1) {
    return 'Synced \"$p0\": $p1 apps cached locally for 0ms offline search.';
  }

  @override
  String extStStoreZipExceedsTheMb(String p0) {
    return 'Store ZIP exceeds the $p0 MB safety limit. Raw GitHub branch archives often bundle large screenshots — use the repository\'s lightweight Release .zip instead.';
  }

  @override
  String get extStStoreDownloadReturnedHttp404 =>
      'Store download returned HTTP 404 (the upstream repository or branch may have moved, been renamed, or been taken offline). Please verify the URL or choose another store.';

  @override
  String get extStPleaseEnterBothStoreName =>
      'Please enter both store name and ZIP URL.';

  @override
  String get extStManageExternalAppStores => 'Manage External App Stores';

  @override
  String get extStNoThirdPartyStoresAre =>
      'No third-party stores are enabled by default. Subscribing downloads one ZIP index cached locally for offline browsing.';

  @override
  String get extStOptionalMirrorPrefixAppliedTo =>
      'Optional Mirror Prefix (applied to ZIP URL)';

  @override
  String get extStExampleHttpsGhProxyCom =>
      'Example: https://gh-proxy.com/ (must start with https:// and end with /; prepended to GitHub ZIP URLs).';

  @override
  String get extStTipTheMirrorPrefixSpeeds =>
      'Tip: The mirror prefix speeds up store ZIP downloads only. If Docker image pulls time out during install, configure a proxy or registry mirror on your TrueNAS host/router.';

  @override
  String get extStCommunityPresetsOptIn => 'Community Presets (Opt-In)';

  @override
  String extStSubscribedCachedApps(String p0) {
    return 'Subscribed · $p0 cached apps';
  }

  @override
  String get extStRefresh => 'Refresh';

  @override
  String get extStRemoveStore => 'Remove store';

  @override
  String get extStAdd => 'Add';

  @override
  String get extStSubscribedCustomStores => 'Subscribed Custom Stores';

  @override
  String get extStAddCustomXCasaosZip => 'Add Custom x-casaos ZIP Store';

  @override
  String get extStStoreName => 'Store Name';

  @override
  String get extStEGMyCommunityStore => 'e.g. My Community Store';

  @override
  String get extStStoreZipUrlHttps => 'Store ZIP URL (HTTPS)';

  @override
  String get extStAddSync => 'Add & Sync';

  @override
  String get extStDone => 'Done';

  @override
  String get onbQuickStartGuide => 'Quick Start Guide';

  @override
  String get onbSkip => 'Skip';

  @override
  String get onbIHaveTruenas => 'I Have TrueNAS';

  @override
  String get onbTryDemoNas => 'Try Demo NAS';

  @override
  String get onbTryBuiltInDemoFirst => 'Try Built-in Demo First';

  @override
  String get onbStep1Question => 'Where would you like to start?';

  @override
  String get onbStep1Subtitle =>
      'Answer 1–3 quick questions to tailor PoolDeck, or skip anytime.';

  @override
  String get onbHaveTruenasSubtitle =>
      'Pick read-only or full control, then scan your LAN';

  @override
  String get onbTryDemoSubtitle =>
      'Explore the built-in TrueNAS sandbox — no server needed';

  @override
  String get onbNotInstalledTitle => 'Haven\'t installed TrueNAS yet';

  @override
  String get onbNotInstalledSubtitle =>
      'Video tutorials, official ISO downloads, and docs';

  @override
  String get onbStep2Question => 'How would you like to connect first?';

  @override
  String get onbStep2Subtitle =>
      'Switch between Read-Only and Full Control anytime after connecting.';

  @override
  String get onbAccessReadOnlyTitle => 'Read-Only Inspection (Recommended)';

  @override
  String get onbAccessReadOnlySubtitle =>
      'Inspect drives, pools, and apps safely with zero risk of changes. Uses session-only login by default; unlock or save credentials anytime.';

  @override
  String get onbAccessAdminTitle => 'Manage Directly (Full Control)';

  @override
  String get onbAccessAdminSubtitle =>
      'Create pools, shared folders, snapshots, and apps right away';

  @override
  String get onbStep3Question => 'Which interface style fits you best?';

  @override
  String get onbStep3Subtitle =>
      'Switch freely between Simple and Pro modes anytime from the top bar or Settings.';

  @override
  String get onbModeSimpleTitle => 'Simple Mode (Recommended)';

  @override
  String get onbModeSimpleSubtitle =>
      'Plain-language home NAS controls without ZFS jargon clutter';

  @override
  String get onbModeProTitle => 'Pro Admin Mode';

  @override
  String get onbModeProSubtitle =>
      'Surface full ZFS datasets, ZVOLs, VMs, networking, and diagnostics';

  @override
  String onbStepProgress(String current, String total) {
    return 'Step $current of $total';
  }

  @override
  String get onbReopenQuickStart => 'Reopen Quick Start';

  @override
  String get onbInstallResourcesTitle => 'TrueNAS Install & Tutorial Resources';

  @override
  String get onbInstallPrereqNote =>
      'PoolDeck connects to TrueNAS 25.10+ on any 64-bit PC or NAS (8 GB+ RAM, separate boot SSD & data drives). Follow an up-to-date video walkthrough or official docs below:';

  @override
  String get onbTutorialSearchQuery =>
      'TrueNAS Community Edition 25.10 install tutorial';

  @override
  String get onbSearchVideoTutorials => 'Search YouTube Tutorials';

  @override
  String get onbSearchVideoTutorialsSubtitle =>
      'youtube.com — watch up-to-date setup walkthroughs';

  @override
  String get onbCopySearchQuery => 'Copy search keyword';

  @override
  String get onbSearchQueryCopied =>
      'Search keyword copied — paste it into any video or search app.';

  @override
  String get onbOfficialDownloadTitle => 'Official TrueNAS Download';

  @override
  String get onbOfficialDownloadSubtitle =>
      'www.truenas.com/download — free Community Edition ISO';

  @override
  String get onbOfficialDocsTitle => 'Official TrueNAS Documentation';

  @override
  String get onbOfficialDocsSubtitle =>
      'www.truenas.com/docs — hardware requirements & setup reference';

  @override
  String get onbLinkCopiedFallback =>
      'Could not open browser automatically — link copied to clipboard.';

  @override
  String get onbManualCopyFallback =>
      'Could not open browser or copy automatically — select and copy below:';

  @override
  String get settingsInstallResourcesTitle =>
      'TrueNAS Install & Docs Resources';

  @override
  String get settingsInstallResourcesSubtitle =>
      'Open official TrueNAS downloads, docs, and video tutorial search';

  @override
  String get onbServerCredentialsSavedProtectWith =>
      'Server credentials saved — protect with Biometric Lock?';

  @override
  String get onbRequiresDeviceBiometricsWhenReturning =>
      'Requires device biometrics when returning to the app or unlocking Full Admin. Toggle anytime in Settings.';

  @override
  String get onbAuthenticateToEnablePooldeckBiometric =>
      'Authenticate to enable PoolDeck Biometric Lock';

  @override
  String get onbBiometricLockEnabled => 'Biometric Lock enabled.';

  @override
  String get onbEnableNow => 'Enable Now';

  @override
  String get onbNotNow => 'Not Now';

  @override
  String get actPoolScrubCheck => 'Pool Scrub Check';

  @override
  String get actCreateStoragePool => 'Create Storage Pool';

  @override
  String get actReplaceFaultyDrive => 'Replace Faulty Drive';

  @override
  String get actImportExistingPool => 'Import Existing Pool';

  @override
  String get actWipeUnusedDrive => 'Wipe Unused Drive';

  @override
  String get actInstallApp => 'Install App';

  @override
  String get actUpgradeApp => 'Upgrade App';

  @override
  String get actStartApp => 'Start App';

  @override
  String get actStopApp => 'Stop App';

  @override
  String get actDeleteApp => 'Delete App';

  @override
  String get actSyncOfficialCatalog => 'Sync Official Catalog';

  @override
  String get actCloudSyncTask => 'Cloud Sync Task';

  @override
  String get actZfsReplicationTask => 'ZFS Replication Task';

  @override
  String get actTruenasSystemUpdate => 'TrueNAS System Update';

  @override
  String get actExportConfigBackup => 'Export Config Backup';

  @override
  String get actRestoreConfigBackup => 'Restore Config Backup';

  @override
  String get actStartVirtualMachine => 'Start Virtual Machine';

  @override
  String get actStopVirtualMachine => 'Stop Virtual Machine';

  @override
  String get actBulkBackgroundOperation => 'Bulk Background Operation';

  @override
  String get actSystemJob => 'System Job';

  @override
  String actAbortJob(String p0) {
    return 'Abort Job #$p0?';
  }

  @override
  String actSendAbortSignalToTruenas(String p0) {
    return 'Send abort signal to TrueNAS for \"$p0\". In-flight operations may stop partway.';
  }

  @override
  String get actJustNow => 'Just now';

  @override
  String actMAgo(String p0) {
    return '${p0}m ago';
  }

  @override
  String actHAgo(String p0) {
    return '${p0}h ago';
  }

  @override
  String actDAgo(String p0) {
    return '${p0}d ago';
  }

  @override
  String get actActivityCenter => 'Activity Center';

  @override
  String get actLiveTruenasSystemAlertsWith =>
      'Live TrueNAS system alerts with deep links to affected resources';

  @override
  String get actLiveProgressForScrubBackup =>
      'Live progress for Scrub, Backup, App Deployments & OS Updates';

  @override
  String get actDismissAll => 'Dismiss All';

  @override
  String get actRefresh => 'Refresh';

  @override
  String actAlerts(String p0) {
    return 'Alerts ($p0)';
  }

  @override
  String actJobsActive(String p0) {
    return 'Jobs ($p0 active)';
  }

  @override
  String get actJobs => 'Jobs';

  @override
  String actCritical(String p0) {
    return 'Critical ($p0)';
  }

  @override
  String actNotice(String p0) {
    return 'Notice ($p0)';
  }

  @override
  String get actNoActiveAlertsToReview => 'No active alerts to review.';

  @override
  String actFailed(String p0) {
    return 'Failed ($p0)';
  }

  @override
  String get actNoMatchingTruenasBackgroundJobs =>
      'No matching TrueNAS background jobs.';

  @override
  String get actAbort => 'Abort';

  @override
  String get actHideJson => 'Hide JSON';

  @override
  String get actInspectJobJson => 'Inspect Job JSON';

  @override
  String get alrtActivityCenterAlertsJobs => 'Activity Center (Alerts & Jobs)';

  @override
  String get alrtBackgroundJobsQueue => 'Background Jobs Queue';

  @override
  String get alrtSystemAlerts => 'System Alerts';

  @override
  String get bnrNetworkChangesPermanentlySaved =>
      'Network changes permanently saved';

  @override
  String bnrCheckInFailed(String p0) {
    return 'Check-in failed: $p0';
  }

  @override
  String get bnrRolledBackToPreviousNetwork =>
      'Rolled back to previous network config';

  @override
  String bnrRollbackFailed(String p0) {
    return 'Rollback failed: $p0';
  }

  @override
  String bnrNetworkAntiLockoutTestS(String p0) {
    return 'Network Anti-Lockout Test · ${p0}s until auto-rollback';
  }

  @override
  String get bnrRollback => 'Rollback';

  @override
  String get bnrKeepChanges => 'Keep Changes';

  @override
  String get appEdInvalidComposeYaml => 'Invalid Compose YAML.';

  @override
  String get appEdHighRiskFindingsDetectedAcknowledge =>
      'High-risk findings detected — acknowledge the safety box below first.';

  @override
  String appEdEditCompose(String p0) {
    return 'Edit Compose: $p0';
  }

  @override
  String appEdAppConfiguration(String p0) {
    return 'App Configuration: $p0';
  }

  @override
  String get appEdLoadedViaOfficialAppConfig =>
      'Loaded via official app.config · Linted & previewed before app.update';

  @override
  String get appEdLiveOfficialCatalogConfigurationSnapshot =>
      'Live official catalog configuration snapshot (secrets masked)';

  @override
  String get appEdEditFullFormInTruenas => 'Edit Full Form in TrueNAS';

  @override
  String get appEdReadOnlyView => 'Read-Only (View)';

  @override
  String get appEdPreviewUpdate => 'Preview & Update';

  @override
  String get appEdLoadingLiveConfiguration => 'Loading live configuration…';

  @override
  String get appEdReLint => 'Re-Lint';

  @override
  String get appEdCopiedComposeYaml => 'Copied Compose YAML';

  @override
  String appEdDetectedDockerComposeIncludeExternal(String p0) {
    return 'Detected Docker Compose include ($p0 external file(s)): PoolDeck preserves include directives verbatim; services inside external files are not linted inline.';
  }

  @override
  String appEdSecurityLinterFindingSIncl(String p0) {
    return 'Security Linter: $p0 finding(s) incl. High Risk';
  }

  @override
  String appEdSecurityLinterAdvisories(String p0) {
    return 'Security Linter Advisories ($p0)';
  }

  @override
  String get appEdIUnderstandTheHighRisk =>
      'I understand the high-risk findings above and confirm updating';

  @override
  String get appEdOfficialCatalogAppsUseTruenas =>
      'Official catalog apps use TrueNAS dynamic form schemas. Live settings are shown below with secrets masked. Use the button below to edit the full native form, or convert to Custom Compose for inline YAML editing.';

  @override
  String get appEdNoConfigurationEntriesReturned =>
      'No configuration entries returned.';

  @override
  String appEdNestedKeys(String p0) {
    return '$p0 nested keys';
  }

  @override
  String appEdItems(String p0) {
    return '$p0 items';
  }

  @override
  String get appEdCopiedMaskedConfigJson => 'Copied masked config JSON';

  @override
  String get appEdCopyMaskedJson => 'Copy Masked JSON';

  @override
  String get uiJsonPayloadPreview => 'JSON Payload Preview';

  @override
  String uiLines(String p0) {
    return '$p0 lines';
  }

  @override
  String get uiExpandFullscreen => 'Expand fullscreen';

  @override
  String get uiCopied => 'Copied';

  @override
  String get uiCopyFormattedJson => 'Copy formatted JSON';

  @override
  String get catInInstalledViaTheOfficialTruenas =>
      'Installed via the official TrueNAS Catalog with native upgrade and rollback support.';

  @override
  String catInInstallOfficialApp(String p0) {
    return 'Install Official App: $p0';
  }

  @override
  String get catInCouldNotLoadOfficialTruenas =>
      'Could not load official TrueNAS Catalog schema (catalog may not be synced yet or NAS is offline).';

  @override
  String get catInRetry => 'Retry';

  @override
  String get catInUseOfflineComposeFallback => 'Use Offline Compose Fallback';

  @override
  String get catInThisOfficialAppRequiresAdvanced =>
      'This official app requires advanced conditional fields. Complete installation in TrueNAS Native WebUI:';

  @override
  String get catInOpenNativeTruenasInstallPage =>
      'Open Native TrueNAS Install Page';

  @override
  String get catInGenerateStrongSecret => 'Generate strong secret';

  @override
  String get catInAdditionalStorageMountsMediaData =>
      'Additional Storage Mounts (Media / Data)';

  @override
  String get catInAddMount => 'Add Mount';

  @override
  String get catInClickAddMountToAttach =>
      'Click \"Add Mount\" to attach Shared Spaces or /mnt/ folders into the container (e.g. /media).';

  @override
  String get catInContainerMountPath => 'Container Mount Path';

  @override
  String get catInRemoveMount => 'Remove mount';

  @override
  String get catInHostSpaceDatasetPath => 'Host Space / Dataset Path';

  @override
  String get catInDoNotMount => 'Do not mount';

  @override
  String get catInReadOnlyMountKeepsExisting =>
      'Read-only mount (keeps existing ACLs unchanged; ideal for media libraries)';

  @override
  String catInStorage(String p0) {
    return 'Storage: $p0';
  }

  @override
  String catInSharedSpace(String p0) {
    return 'Shared Space ($p0)';
  }

  @override
  String get catInWritableSpacesReceiveMergePreserving =>
      'Writable spaces receive merge-preserving apps (UID 568) access; protected ACL datasets stay locked';

  @override
  String get catInPickASharedSpaceFor =>
      'Pick a shared space for app data; protected folders stay locked';

  @override
  String get catInTruenasManagedVolumeIxvolume =>
      'TrueNAS Managed Volume (ixVolume)';

  @override
  String get catInAutomaticSystemStorageRecommended =>
      'Automatic System Storage (Recommended)';

  @override
  String get catInPassthroughIgpuGpuHardwareTranscoding =>
      'Passthrough iGPU / GPU Hardware Transcoding';

  @override
  String get catInEnableHardwareAccelerationRecommended =>
      'Enable Hardware Acceleration (Recommended)';

  @override
  String get catInWebuiPort => 'WebUI Port';

  @override
  String catInDefaultPortIsInUse(String p0, String p1) {
    return 'Default port $p0 is in use; auto-selected $p1';
  }

  @override
  String get catInTimezoneTz => 'Timezone (TZ)';

  @override
  String get catInAdvancedParameters => 'Advanced Parameters';

  @override
  String get catInExtraMountsTimezoneOptionalSettings =>
      'Extra mounts, timezone & optional settings (pre-filled)';

  @override
  String get psWizMirrorRedundancy => 'Mirror Redundancy';

  @override
  String get psWiz1DriveTolerance => '1-Drive Tolerance';

  @override
  String get psWiz2DriveTolerance => '2-Drive Tolerance';

  @override
  String get psWizNoRedundancy => 'No Redundancy';

  @override
  String psWizSwitchToOptimalZeroWaste(String p0, String p1, String p2) {
    return 'Switch to Optimal Zero-Waste Layout ($p0 matched drives • $p1 • $p2 usable)';
  }

  @override
  String get psWizAllSsdNvmePoolDetected =>
      'All-SSD/NVMe pool detected: enable ZFS Auto-TRIM after creation (Recommended)';

  @override
  String get psWizCreatingAPoolErasesExisting =>
      'Creating a pool erases existing data on the selected drives. You will confirm this in the next preview step.';

  @override
  String psWizWayMirrorCopies1Drive(String p0) {
    return '$p0-Way Mirror ($p0 copies, 1-drive usable)';
  }

  @override
  String psWizAllDrivesStoreIdenticalCopies(String p0, String p1) {
    return 'All $p0 drives store identical copies (survives $p1 failures), giving 1-drive usable capacity (not striped RAID10).';
  }

  @override
  String psWizFree(String p0, String p1) {
    return '$p0 ($p1 free)';
  }

  @override
  String get psWizUseLettersNumbersHyphensOr =>
      'Use letters, numbers, hyphens (-), or underscores (_); add plain notes below';

  @override
  String get psWizTipTruenasDisablesSmbLogin =>
      'Tip: TrueNAS disables SMB login for truenas_admin by default. Create your first family SMB account (e.g. alex) so Windows, Mac & phones can sign in.';

  @override
  String get psWizUse232LowercaseAscii =>
      'Use 2-32 lowercase ASCII letters/digits';

  @override
  String get psWizPasswordMustBeAtLeast => 'Password must be at least 4 chars';

  @override
  String get psWizCreateGrantReadWrite => 'Create & Grant Read/Write';

  @override
  String get psWizUseLowercaseAsciiLettersDigits =>
      'Use lowercase ASCII letters, digits, _ or - only (e.g. alex), starting with a letter.';

  @override
  String get psWizPleaseEnterAValidLogin =>
      'Please enter a valid login username.';

  @override
  String get psWizPleaseEnterTheMemberDisplay =>
      'Please enter the member display name.';

  @override
  String get psWizPasswordsDoNotMatch => 'Passwords do not match.';

  @override
  String psWizCreateFamilyMember(String p0) {
    return 'Create Family Member: $p0';
  }

  @override
  String psWizCreatesALocalSmbEnabled(String p0) {
    return 'Creates a local SMB-enabled TrueNAS user ($p0) for shared folders without system admin privileges. Password is redacted.';
  }

  @override
  String psWizCreateLocalSmbUser(String p0, String p1) {
    return 'Create local SMB user $p0 ($p1)';
  }

  @override
  String get psWizEGAlexLowercaseAscii => 'e.g. alex (lowercase ASCII)';

  @override
  String get psWizEGAlexChen => 'e.g. Alex Chen';

  @override
  String get psWizConfirmPassword => 'Confirm Password';

  @override
  String bayFree(String p0) {
    return '$p0 free';
  }

  @override
  String bayResilvering(String p0) {
    return 'Resilvering • $p0%';
  }

  @override
  String bayDriveCrit(String p0) {
    return '$p0 Drive Crit';
  }

  @override
  String bayDriveWarn(String p0) {
    return '$p0 Drive Warn';
  }

  @override
  String bayDrives(String p0) {
    return '$p0 drives';
  }

  @override
  String bayCritical(String p0) {
    return '$p0 critical';
  }

  @override
  String bayWarn(String p0) {
    return '$p0 warn';
  }

  @override
  String get bay0Errors => '0 errors';

  @override
  String bayPeakC(String p0) {
    return 'Peak $p0°C';
  }

  @override
  String bayD(String p0) {
    return '${p0}d';
  }

  @override
  String get bayScrubNow => 'Scrub Now';

  @override
  String get bayCheckHealth => 'Check Health';

  @override
  String get bayProtectedByReadOnlyGuardrail =>
      'Protected by read-only guardrail; inspect schedule here or manage in TrueNAS WebUI';

  @override
  String get bayScrubTrim => 'Scrub & TRIM';

  @override
  String get bayMaintenance => 'Maintenance';

  @override
  String get bayDataVdevsData => 'Data VDEVs (DATA)';

  @override
  String get bayDataDrives => 'Data Drives';

  @override
  String get bayMetadataVdevSpecial => 'Metadata VDEV (SPECIAL)';

  @override
  String get bayMetadataDrives => 'Metadata Drives';

  @override
  String get bayDedupVdevDedup => 'Dedup VDEV (DEDUP)';

  @override
  String get bayReadCacheL2arc => 'Read Cache (L2ARC)';

  @override
  String get bayWriteLogSlog => 'Write Log (SLOG)';

  @override
  String get bayHotSparesSpare => 'Hot Spares (SPARE)';

  @override
  String bayDriveBays(String p0) {
    return 'Drive Bays ($p0)';
  }

  @override
  String get bayBays => 'Bays';

  @override
  String get bayIssues => 'Issues';

  @override
  String get bayTemp => 'Temp';

  @override
  String get bayNvmeNoSensor => 'NVMe · No sensor';

  @override
  String get bayNoSensor => 'No sensor';

  @override
  String get bayExportedZfsPoolDrive => 'Exported ZFS Pool Drive';

  @override
  String get bayUnusedStandbyDrive => 'Unused Standby Drive';

  @override
  String bayExportedPool(String p0) {
    return 'Exported pool ($p0)';
  }

  @override
  String get bayUnassigned => 'UNASSIGNED';

  @override
  String get bayAlwaysOnNoSpindown => 'Always On (No spindown)';

  @override
  String bayStandbyAfterMin(String p0) {
    return 'Standby after $p0 min';
  }

  @override
  String get bayDisabledMaxPerformance => 'Disabled (Max performance)';

  @override
  String get baySolidStateNoSpindle => 'Solid-State (No spindle)';

  @override
  String bayDriveHardwareDetails(String p0) {
    return 'Drive Hardware Details: $p0';
  }

  @override
  String get bayVdevRole => 'Vdev Role';

  @override
  String get bayZfsStatus => 'ZFS Status';

  @override
  String get bayModel => 'Model';

  @override
  String get bayFullSerial => 'Full Serial';

  @override
  String get bayMediaBus => 'Media / Bus';

  @override
  String get baySpindleRpm => 'Spindle RPM';

  @override
  String get bayCapacity => 'Capacity';

  @override
  String get bayTemperature => 'Temperature';

  @override
  String bayCWarnCCritC(String p0, String p1, String p2) {
    return '$p0°C (Warn ≥$p1°C · Crit ≥$p2°C)';
  }

  @override
  String get bayNA => 'N/A';

  @override
  String get bayZfsIOErrors => 'ZFS I/O Errors';

  @override
  String get bayPowerBusPolicy => 'Power & Bus Policy';

  @override
  String get bayTransferMode => 'Transfer Mode';

  @override
  String get bayHddStandby => 'HDD Standby';

  @override
  String get bayAdvPowerMgmt => 'Adv. Power Mgmt';

  @override
  String get bay24HourThermalTelemetry => '24-Hour Thermal Telemetry';

  @override
  String get bay24hMin => '24h Min';

  @override
  String get bay24hAvg => '24h Avg';

  @override
  String get bay24hPeak => '24h Peak';

  @override
  String get bayFetching24hTemperatureHistory =>
      'Fetching 24h temperature history…';

  @override
  String get bayNo24hTemperatureAggregateRecorded =>
      'No 24h temperature aggregate recorded yet (virtual/USB drives or recently booted hosts may lack samples).';

  @override
  String bayNativeDiskHealth(String p0) {
    return 'Native Disk Health · $p0';
  }

  @override
  String get bayAggregatedFromOfficialTruenasTelemetry =>
      'Aggregated from official TrueNAS telemetry (ZFS I/O errors, 24h thermals & system SMART alerts). For power-on hours, raw 05/C5/C6 attributes, or NVMe wear charts, pair with Scheduled SMART Self-Tests or deploy Scrutiny from the App Center.';

  @override
  String get bayAdvancedMaintenance => 'Advanced Maintenance';

  @override
  String get bayOnlyNeededWhenRepurposingDrives =>
      'Only needed when repurposing drives with leftover partitions';

  @override
  String get bayQuickWipeClearsPartitionTables =>
      'Quick Wipe clears partition tables and leftover pool labels on this unused drive so it can join a new pool. Requires confirmation before running.';

  @override
  String get bayQuickWipeUnusedDrive => 'Quick Wipe Unused Drive';

  @override
  String bayOldZfsPoolWipeFirst(String p0) {
    return 'Old ZFS pool ($p0) • Wipe first';
  }

  @override
  String get bayWipeOldPool => 'Wipe Old Pool';

  @override
  String baySavedPowerLabelSettingsFor(String p0) {
    return 'Saved power & label settings for $p0.';
  }

  @override
  String get bayPowerStandbyBayLabel => 'Power, Standby & Bay Label';

  @override
  String bayStandbyApm(String p0, String p1) {
    return 'Standby: $p0 • APM: $p1';
  }

  @override
  String get bayDriveDescriptionBayLabel => 'Drive Description / Bay Label';

  @override
  String get bayHddStandbyTimer => 'HDD Standby Timer';

  @override
  String get bayAlwaysOnRecommended => 'Always On (Recommended)';

  @override
  String bayAfterMin(String p0) {
    return 'After $p0 min';
  }

  @override
  String get bayAdvancedPowerManagementApm => 'Advanced Power Management (APM)';

  @override
  String get bayDisabledDefault => 'Disabled (Default)';

  @override
  String get bayPreviewSave => 'Preview & Save';

  @override
  String get uiScrollDownForMoreOptions => 'Scroll down for more options';

  @override
  String pdUiDelete(String p0) {
    return 'Delete \"$p0\"?';
  }

  @override
  String get pdUiRemovesThisSavedServerProfile =>
      'Removes this saved server profile, stored credentials, pinned TLS fingerprint, and local UI state from this device (TrueNAS data is untouched).';

  @override
  String get pdUiReadyToSetUpYour => 'Ready to Set Up Your First Pool';

  @override
  String get pdUiFollowThe3StepSetup =>
      'Follow the 3-step setup guide below to create your first pool.';

  @override
  String pdUiDriveSReportedSmartOr(String p0) {
    return '$p0 drive(s) reported SMART or thermal warnings — inspect in Storage';
  }

  @override
  String pdUiDriveSReportedCriticalSmart(String p0) {
    return '$p0 drive(s) reported critical SMART anomalies — inspect & back up immediately';
  }

  @override
  String pdUiViewAlertS(String p0) {
    return 'View $p0 alert(s)';
  }

  @override
  String pdUiSeeingThisOnceOnYour(String p0) {
    return '$p0\nSeeing this once on your own home LAN is normal for self-signed NAS devices.';
  }

  @override
  String get pdUiExpiredCertificateNoticeTruenasBuilt =>
      'Expired certificate notice: TrueNAS built-in self-signed certificates do not auto-renew. If this is your own NAS, trusting this SHA-256 fingerprint still connects over encrypted TLS.';

  @override
  String get pdUiSubject => 'Subject';

  @override
  String get pdUiIssuer => 'Issuer';

  @override
  String get pdUiValid => 'Valid';

  @override
  String get pdUiPreviouslyTrustedFingerprintSha256 =>
      'Previously Trusted Fingerprint (SHA-256)';

  @override
  String get pdUiPresentedNewFingerprintSha256 =>
      'Presented New Fingerprint (SHA-256)';

  @override
  String get pdUiDestructiveActionThisOperationErases =>
      'DESTRUCTIVE ACTION: This operation erases, overwrites, or disrupts data/services and cannot be undone!';

  @override
  String get pdUiCopyAll => 'Copy all';

  @override
  String get pdUiDestructive => 'DESTRUCTIVE';

  @override
  String get pdUiIUnderstandTheDestructiveImpact =>
      'I understand the destructive impact and want to proceed';

  @override
  String pdUiTypeToConfirm(String p0) {
    return 'Type \"$p0\" to confirm';
  }

  @override
  String get pdUiWaitingForTruenasMiddleware =>
      'Waiting for TrueNAS background task…';

  @override
  String get pdUiOk => 'OK';

  @override
  String get pdUi3StepQuickSetupGuide => '3-Step Quick Setup Guide';

  @override
  String pdUi3CompletedFinishTheseSteps(String p0) {
    return '$p0 / 3 completed • Finish these steps to get your family connected';
  }

  @override
  String get pdUiDismiss => 'Dismiss';

  @override
  String get pdUiFreshNasDetectedCurrentlyIn =>
      'Fresh NAS detected — currently in Read-Only Inspection mode';

  @override
  String get pdUiUnlockFullManagement => 'Unlock Full Management';

  @override
  String get pdUiCreateAProtectedStoragePool =>
      'Create a Protected Storage Pool';

  @override
  String get pdUiGroupUnusedDrivesWithDrive =>
      'Group unused drives with drive-failure protection.';

  @override
  String get pdUiCreatePool => 'Create Pool';

  @override
  String get pdUiAddAFamilySmbAccount => 'Add a Family SMB Account';

  @override
  String get pdUiTruenasDisablesSmbLoginFor =>
      'TrueNAS disables SMB login for admin; create a daily member account.';

  @override
  String get pdUiAddMember => 'Add Member';

  @override
  String get pdUiCreateYourFirstSharedSpace => 'Create Your First Shared Space';

  @override
  String get pdUiCreateAFolderAssignPermissions =>
      'Create a folder, assign permissions, and publish an SMB share in one step.';

  @override
  String get pdUiCreateSpace => 'Create Space';

  @override
  String pdUiTruenasIsOlderThanThe(String p0) {
    return 'TrueNAS $p0 is older than the recommended 25.10 baseline. Some features may be limited or unavailable; upgrading is recommended.';
  }

  @override
  String get pdUiOsKeychainUnavailableRunningIn =>
      'OS Keychain unavailable — running in volatile memory mode (encrypted local backups disabled to prevent data loss).';

  @override
  String pdUiConnectionInterruptedReconnectingAttempt5(String p0) {
    return 'Connection interrupted — reconnecting (attempt $p0/5)… current view preserved';
  }

  @override
  String get pdUiUntrustedTlsCertificateEncounteredDuring =>
      'Untrusted TLS certificate encountered during reconnect — verify fingerprint to resume';

  @override
  String get pdUi2faSessionDisconnectedReturnTo =>
      '2FA session disconnected — return to sign in with a fresh OTP code';

  @override
  String get pdUiDisconnectedFromTruenasReturnTo =>
      'Disconnected from TrueNAS — return to sign in to re-authenticate';

  @override
  String get pdUiDisconnectedFromTruenasDisplayingCached =>
      'Disconnected from TrueNAS — displaying cached data';

  @override
  String get pdUiVerifyCert => 'Verify cert';

  @override
  String get pdUiRetryNow => 'Retry now';

  @override
  String get pdUiSignOut => 'Sign out';

  @override
  String get uiSwitchOrDisconnectServer => 'Switch or Disconnect Server';

  @override
  String get uiAddServer => 'Add Server';

  @override
  String get uiDisconnect => 'Disconnect';

  @override
  String get uiCurrentlyConnected => 'Currently Connected';

  @override
  String get uiLocalDemoSandbox => 'Local Demo Sandbox';

  @override
  String get uiEditConnection => 'Edit connection';

  @override
  String get uiHostPowerControl => 'Host Power Control';

  @override
  String get uiRebootNas => 'Reboot NAS';

  @override
  String get uiShutDownNas => 'Shut Down NAS';

  @override
  String uiOtherSavedServers(String p0) {
    return 'Other Saved Servers ($p0)';
  }

  @override
  String get uiNoOtherSavedServersYet =>
      'No other saved servers yet. Tap \"Add Server\" below to add another TrueNAS.';

  @override
  String get uiEditServer => 'Edit server';

  @override
  String fbrFileExceedsInlinePreviewLimit(String p0) {
    return 'File exceeds inline preview limit ($p0). Use Download instead.';
  }

  @override
  String fbrLoadingPreview(String p0) {
    return 'Loading preview: $p0…';
  }

  @override
  String get fbrUnableToDecodeImageDownload =>
      'Unable to decode image; download to view.';

  @override
  String get fbrSaveLocally => 'Save Locally';

  @override
  String get fbrCopiedTextToClipboard => 'Copied text to clipboard';

  @override
  String fbrDownloading(String p0) {
    return 'Downloading $p0…';
  }

  @override
  String fbrSavedCleanly(String p0) {
    return 'Saved \"$p0\" cleanly.';
  }

  @override
  String get fbrSaveFileLocally => 'Save File Locally';

  @override
  String get fbrDestinationPath => 'Destination Path';

  @override
  String get fbrSave => 'Save';

  @override
  String fbrSavedTo(String p0) {
    return 'Saved to $p0';
  }

  @override
  String get fbrCreatingFolder => 'Creating folder…';

  @override
  String get fbrFileExceedsThe50Mb =>
      'File exceeds the 50 MB quick-upload limit. Use SMB share or FileBrowser for large files.';

  @override
  String get fbrUploadFile50Mb => 'Upload File (<= 50 MB)';

  @override
  String get fbrLocalFilePath => 'Local File Path';

  @override
  String get fbrPathToFileTxt => '/path/to/file.txt';

  @override
  String get fbrUpload => 'Upload';

  @override
  String get fbrLocalFileNotFound => 'Local file not found.';

  @override
  String fbrUploading(String p0) {
    return 'Uploading $p0…';
  }

  @override
  String fbrUploaded(String p0) {
    return 'Uploaded \"$p0\"';
  }

  @override
  String fbrBrowseFiles(String p0) {
    return 'Browse Files: $p0';
  }

  @override
  String get fbrNewFolder => 'New Folder';

  @override
  String get fbrQuickViewerUploaderPreviewDownload =>
      'Quick viewer & uploader (preview, download, new folder, <=50 MB upload without altering ACLs). Note: TrueNAS official API intentionally omits remote rename/delete — install FileBrowser in Apps, or use the SMB mount guide below for bulk edits & large videos.';

  @override
  String get fbrReadOnlySafeModeBrowse =>
      'Read-only safe mode: browse, preview images/text, and download without altering files or ACLs (TrueNAS official API also omits remote delete).';

  @override
  String get fbrOpenFilebrowser => 'Open FileBrowser';

  @override
  String get fbrSmbMountGuide => 'SMB Mount Guide';

  @override
  String get fbrUpOneLevel => 'Up one level';

  @override
  String get fbrFolderFilter => 'Folder Filter';

  @override
  String get fbrTruesearchIndex => 'TrueSearch Index';

  @override
  String fbrIndexed(String p0) {
    return 'Indexed ($p0)';
  }

  @override
  String get fbrSearchIndex => 'Search Index';

  @override
  String get fbrSearchRecursivelyAcrossSubdirectoriesVia =>
      'Search recursively across subdirectories via TrueSearch…';

  @override
  String get fbrFilterFilesInThisFolder => 'Filter files in this folder…';

  @override
  String get fbrEnterAFilenameKeywordTo =>
      'Enter a filename keyword to search across subdirectories';

  @override
  String get fbrNoMatchingFiles => 'No matching files';

  @override
  String get fbrThisFolderIsEmpty => 'This folder is empty';

  @override
  String get fbrFolder => 'Folder';

  @override
  String get fbrTapToPreview => 'Tap to preview';

  @override
  String get fbrDownloadFile => 'Download file';

  @override
  String get fbrEnterAValidFolderName =>
      'Enter a valid folder name (no / or ..).';

  @override
  String get fbrFolderName => 'Folder Name';

  @override
  String get fbrCreate => 'Create';

  @override
  String get mntPathMustStartWithMnt =>
      'Path must start with /mnt/<pool>/ and cannot contain \"..\"';

  @override
  String get mntThisPathBelongsToA =>
      'This path belongs to a Read-Only Protected dataset (complex ACL). Auto-ACL mutation is blocked; pick a writable space or enable read-only mount.';

  @override
  String mntProtectedAutoAclDisabled(String p0) {
    return '$p0 (Protected · Auto-ACL disabled)';
  }

  @override
  String get mntCustomMntDatasetPath => 'Custom /mnt/ dataset path…';

  @override
  String get mntHostAbsolutePath => 'Host absolute path';

  @override
  String get mntReadOnlyMountKeepsExisting =>
      'Read-only mount: keeps existing ACL permissions unchanged.';

  @override
  String get plsConfigureAutoRefreshRate => 'Configure auto-refresh rate';

  @override
  String get plsRefreshAllNow => 'Refresh All Now';

  @override
  String get plsCpuActivity => 'CPU Activity';

  @override
  String plsLoad(String p0) {
    return 'Load $p0';
  }

  @override
  String get plsMemoryAppsZfsArcFree => 'Memory (Apps · ZFS ARC · Free)';

  @override
  String plsSystemApps(String p0) {
    return 'System/Apps $p0';
  }

  @override
  String plsFree(String p0) {
    return 'Free $p0';
  }

  @override
  String plsNic(String p0) {
    return 'NIC $p0';
  }

  @override
  String get plsNetwork => 'Network';

  @override
  String get plsCores => 'cores';

  @override
  String get plsLastUpdated => 'Last updated';

  @override
  String tmWizCapturedSnapshot(String p0) {
    return 'Captured snapshot \"$p0\"';
  }

  @override
  String get tmWizExposeTheClonedRecoveryFolder =>
      'Expose the cloned recovery folder via SMB to copy files out';

  @override
  String tmWizDeletedHistoricalSnapshotLiveFiles(String p0) {
    return 'Deleted historical snapshot \"$p0\" (live files untouched).';
  }

  @override
  String get tmWizThisDatasetIsReadOnly =>
      'This dataset is Read-Only Protected: you can inspect snapshots and run Safe Clone Recovery (non-destructive), while schedule edits and in-place rollback are locked.';

  @override
  String get tmWizSavePolicy => 'Save Policy';

  @override
  String tmWizDelta(String p0, String p1) {
    return '$p0  •  Delta: $p1';
  }

  @override
  String get tmWizDelete => 'Delete';

  @override
  String get tmWizSwapSameBayOfflineFirst => 'Swap Same Bay (Offline First)';

  @override
  String get tmWizOnlineReplaceToSpareBay => 'Online Replace to Spare Bay';

  @override
  String get tmWizOnlineReplaceKeepsTheAging =>
      'Online replace keeps the aging drive online while resilvering onto the spare bay, preserving redundancy.';

  @override
  String get tmWizYourFilesRemainAccessibleDuring =>
      'Your files remain accessible during resilvering. Large drives may take several hours — do not pull another drive until rebuild completes. Track progress in the top-bar Jobs Queue.';

  @override
  String get modeSimple => 'Simple';

  @override
  String get modePro => 'Pro';

  @override
  String get modeSwitchToPro => 'Switch to Pro';

  @override
  String get modeDismissTip => 'Dismiss tip';

  @override
  String modeViewingProSectionViaDirect(String p0) {
    return 'Viewing pro section \"$p0\" via direct link while in Simple Mode.';
  }

  @override
  String get modeEnableProMode => 'Enable Pro Mode';

  @override
  String get deskAutoCare => 'Auto-Care';

  @override
  String get deskChecking => 'Checking…';

  @override
  String get deskAllReady => 'All Ready';

  @override
  String deskPending(String p0) {
    return '$p0 pending';
  }

  @override
  String get deskScrubTrimSmart => 'Scrub, TRIM & SMART';

  @override
  String get deskSecurityBackup => 'Security & Backup';

  @override
  String get desk21CheckAudit => '21-Check Audit';

  @override
  String get deskAuditConfigVault => 'Audit & config vault';

  @override
  String get deskSharesApps => 'Shares & Apps';

  @override
  String deskVmsActive(String p0, String p1) {
    return '$p0/$p1 VMs active';
  }

  @override
  String get deskManageSharedSpaces => 'Manage shared spaces';

  @override
  String get deskTruenasOs => 'TrueNAS OS';

  @override
  String deskUpdate(String p0) {
    return 'Update $p0';
  }

  @override
  String get deskUpToDate => 'Up to Date';

  @override
  String get deskSafeBootEnvRollback => 'Safe Boot Env rollback';

  @override
  String get deskBaysSmart => 'Bays & SMART';

  @override
  String deskUnusedDriveSReadyOpen(String p0) {
    return '$p0 unused drive(s) ready — open Storage to create, expand, or import';
  }

  @override
  String get deskDedup => 'Dedup';

  @override
  String get deskL2arc => 'L2ARC';

  @override
  String get deskSlog => 'SLOG';

  @override
  String get deskExportedZfsPool => 'Exported ZFS Pool';

  @override
  String get deskUnusedStandby => 'Unused Standby';

  @override
  String get deskBootSystem => 'Boot / System';

  @override
  String get deskIdle => 'Idle';

  @override
  String get deskBoot => 'Boot';

  @override
  String deskDrives(String p0) {
    return '$p0 drives';
  }

  @override
  String deskCrit(String p0) {
    return '$p0 crit';
  }

  @override
  String deskHealthy(String p0) {
    return '$p0 healthy';
  }

  @override
  String deskMaxC(String p0) {
    return 'max $p0°C';
  }

  @override
  String deskWarn(String p0) {
    return '$p0 Warn';
  }

  @override
  String deskOk(String p0, String p1) {
    return '$p0/$p1 OK';
  }

  @override
  String get deskDriveHealthMatrix => 'Drive Health Matrix';

  @override
  String get deskOpenBaysSmart => 'Open Bays & SMART';

  @override
  String deskAppsVmsProtectionTasksActive(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
  ) {
    return '$p0/$p1 apps · $p2/$p3 VMs · $p4 protection tasks active';
  }

  @override
  String get deskRunningAppsVms => 'Running Apps & VMs';

  @override
  String deskAll(String p0) {
    return 'All $p0 >';
  }

  @override
  String get deskNoRunningAppsOrVms => 'No running apps or VMs yet';

  @override
  String get deskExplore => 'Explore';

  @override
  String deskOn(String p0) {
    return '$p0 on';
  }

  @override
  String get desk321Protection => '3-2-1 Protection';

  @override
  String get deskManage => 'Manage >';

  @override
  String get deskLocalSnapshots => 'Local Snapshots';

  @override
  String get deskCloudSyncRestic => 'Cloud Sync / Restic';

  @override
  String get deskReplicationRsync => 'Replication / Rsync';

  @override
  String get deskActiveWorkloads321 => 'Active Workloads & 3-2-1 Protection';

  @override
  String get deskOpenAppsCenter => 'Open Apps Center';

  @override
  String get deskNoCredentialWasSavedFor =>
      'No credential was saved for this profile. Address & username are prefilled — enter your password to reconnect (or enable Keychain Save).';

  @override
  String get deskBuiltInDemoSandbox => 'Built-in Demo Sandbox';

  @override
  String get deskDeleteServer => 'Delete server';

  @override
  String get deskAutoReconnectLastServerOn =>
      'Auto-reconnect last server on launch';

  @override
  String get deskPoolsBays => 'Pools & Bays';

  @override
  String get deskDatasetsZvols => 'Datasets & ZVOLs';

  @override
  String get deskBackupSync => 'Backup & Sync';

  @override
  String get deskImportPool => 'Import Pool';

  @override
  String deskDriveSCarryAnExisting(String p0) {
    return '$p0 drive(s) carry an existing exported ZFS pool ready for non-destructive import.';
  }

  @override
  String get deskStorageAutoCareActiveScrub =>
      'Storage Auto-Care active: Scrub, Auto-TRIM & SMART self-tests ready';

  @override
  String deskStorageAutoCareScheduledDisk(String p0) {
    return 'Storage Auto-Care & Scheduled Disk Self-Tests ($p0 pending)';
  }

  @override
  String deskChild(String p0) {
    return '$p0 child';
  }

  @override
  String deskSubfolderShares(String p0) {
    return '$p0 subfolder shares';
  }

  @override
  String get deskInspectParentDataset => 'Inspect Parent Dataset';

  @override
  String deskSystemInternalDatasets(String p0) {
    return 'System Internal Datasets ($p0)';
  }

  @override
  String get deskIxAppsSystemReadOnly =>
      'ix-apps / .system (read-only protected)';

  @override
  String deskSubfolder(String p0) {
    return 'Subfolder · $p0';
  }

  @override
  String get deskNoSharedSpacesYet => 'No shared spaces yet';

  @override
  String get deskUnlockDataset => 'Unlock Dataset';

  @override
  String deskOpenedShare(String p0) {
    return 'Opened share $p0';
  }

  @override
  String get deskCouldNotLaunchOsSmb =>
      'Could not launch OS SMB mount. Use \"Family Connection Card\" to connect manually.';

  @override
  String get deskBrowseFiles => 'Browse Files';

  @override
  String get deskMoreActions => 'More actions';

  @override
  String get deskEditShare => 'Edit Share';

  @override
  String get deskDatasetProperties => 'Dataset Properties';

  @override
  String get deskDeleteSpace => 'Delete Space';

  @override
  String get deskSharePath => 'Share path: ';

  @override
  String get deskParentDataset => '  •  Parent dataset: ';

  @override
  String get deskDataset => 'Dataset: ';

  @override
  String get deskMountpoint => '  •  Mountpoint: ';

  @override
  String deskParentDatasetUsedAvailable(String p0, String p1) {
    return 'Parent dataset used: $p0 • Available: $p1';
  }

  @override
  String deskUsedAvailable(String p0, String p1) {
    return 'Used: $p0 • Available: $p1';
  }

  @override
  String deskSmbSharesHostedInThis(String p0) {
    return 'SMB Shares Hosted in This Dataset ($p0)';
  }

  @override
  String get deskSubdirectorySmbShare => 'Subdirectory SMB Share';

  @override
  String deskThisSmbShareExportsSubfolder(String p0, String p1) {
    return 'This SMB share exports subfolder \"$p0\" inside dataset \"$p1\". Browsing, SMB mounting, and Family Cards target this subfolder directly; ZFS snapshots and dataset ACLs belong to the parent dataset.';
  }

  @override
  String get deskOpenTruenasSmbSettings => 'Open TrueNAS SMB Settings';

  @override
  String get deskUserAccessPermissionsSmbAcl =>
      'User Access Permissions (SMB ACL)';

  @override
  String get deskPermissionsSynced => 'Permissions Synced';

  @override
  String get deskSharedFolders => 'Shared Folders';

  @override
  String get deskNfsBlockS3 => 'NFS / Block / S3';

  @override
  String get deskFamilyMembers => 'Family Members';

  @override
  String get deskSmbSettings => 'SMB Settings';

  @override
  String get deskNfsSettings => 'NFS Settings';

  @override
  String get deskWorkspaceMode => 'Workspace Mode';

  @override
  String get deskProModeAllTruenasAdmin =>
      'Pro Mode: all TrueNAS admin consoles, ZFS internals & power tools';

  @override
  String get deskSimpleModeCalmPlainLanguage =>
      'Simple Mode: calm plain-language home deck; advanced ops hidden until needed';

  @override
  String get deskAlwaysPreviewLowRiskRpc => 'Always Confirm Low-Risk Actions';

  @override
  String get deskWhenOffReversibleActionsRun =>
      'When off, quick reversible actions run directly with a details button; turn on to confirm every change.';

  @override
  String get deskAutoRefreshFrequency => 'Auto-Refresh Frequency';

  @override
  String get deskLightPulseRefreshesCpuRam =>
      'Light pulse refreshes CPU, memory & network traffic; pauses automatically in background.';

  @override
  String get deskScreenCaptureProtection => 'Screen Capture Protection';

  @override
  String get deskBlockScreenshotsScreenRecordingAnd =>
      'Block screenshots/screen recording and hide recent-apps previews (off by default)';

  @override
  String get deskInspectOrClearSavedNas =>
      'Inspect or clear saved NAS profiles and pinned SHA-256 fingerprints';

  @override
  String get deskResetAllCardFoldStates => 'Reset All Card Fold States';

  @override
  String get deskClearRememberedExpandCollapseStates =>
      'Clear remembered expand/collapse states across all servers';

  @override
  String get deskAllCardFoldStatesHave =>
      'All card fold states have been reset';

  @override
  String get deskProModeClickForSimple => 'Pro Mode (click for Simple Mode)';

  @override
  String get deskSimpleModeClickForPro => 'Simple Mode (click for Pro Mode)';

  @override
  String deskSearch(String p0) {
    return 'Search $p0';
  }

  @override
  String get deskWebui => 'WebUI';

  @override
  String get mobAutoCare => 'Auto-Care';

  @override
  String get mobReady => 'Ready';

  @override
  String get mobAudit => 'Audit';

  @override
  String get mob21Checks => '21 Checks';

  @override
  String get mobOfficialUpdateSafeRollback => 'Official Update (Safe Rollback)';

  @override
  String mobPreviewUpdate(String p0) {
    return 'Preview & Update $p0';
  }

  @override
  String get mobBaysSmart => 'Bays & SMART ›';

  @override
  String mobMaxC(String p0) {
    return ' · max $p0°C';
  }

  @override
  String mobDrivesCritical(String p0, String p1, String p2) {
    return '$p0 drives · $p1 critical$p2';
  }

  @override
  String mobDrivesOkWarn(String p0, String p1, String p2, String p3) {
    return '$p0 drives · $p1 OK · $p2 warn$p3';
  }

  @override
  String mobDrivesAllHealthy(String p0, String p1) {
    return '$p0 drives · All healthy$p1';
  }

  @override
  String mobUnusedDriveSManageIn(String p0) {
    return '$p0 unused drive(s) — manage in Storage';
  }

  @override
  String get mobNoCredentialWasSavedFor =>
      'No credential was saved for this profile. Address & username are prefilled — enter your password below (or enable Keychain Save).';

  @override
  String get mobDemo => 'Demo';

  @override
  String get mobManageServer => 'Manage server';

  @override
  String get mobDeleteServer => 'Delete server';

  @override
  String get mobNoNasYetTryBuilt => 'No NAS yet? Try Built-in Demo Sandbox';

  @override
  String get mobUnlock => 'Unlock';

  @override
  String get mobProperties => 'Properties';

  @override
  String mobSubfolderSmbShares(String p0) {
    return 'Subfolder SMB Shares ($p0)';
  }

  @override
  String get mobEncryptedLocked => 'Encrypted & locked';

  @override
  String mobSubfolderShareIn(String p0) {
    return 'Subfolder share · in $p0';
  }

  @override
  String mobParentUsed(String p0, String p1) {
    return '$p0 • Parent used $p1';
  }

  @override
  String mobUsed(String p0, String p1) {
    return '$p0 used • $p1';
  }

  @override
  String get mobMore => 'More';

  @override
  String get mobSmb => 'SMB';

  @override
  String get mobFolders => 'Folders';

  @override
  String get mobNfsS3 => 'NFS / S3';

  @override
  String get mobNfsBlock => 'NFS/Block';

  @override
  String get mobUsers => 'Users';

  @override
  String get mobFamily => 'Family';

  @override
  String get mobEmailAlertsUpsAutoShutdown =>
      'Email alerts & UPS auto-shutdown';

  @override
  String get mobSecurityAuditVault => 'Security Audit & Vault';

  @override
  String get mob21CheckAuditOsConfig => '21-check audit & OS config backups';

  @override
  String get mob2faTls => '2FA & TLS';

  @override
  String get mob2faTotpLoginTlsCertificates =>
      '2FA TOTP login & TLS certificates';

  @override
  String get mobNetworkStaticIp => 'Network & Static IP';

  @override
  String get mobStaticIpDns60sRollback => 'Static IP, DNS & 60s rollback';

  @override
  String get mobStartStopConfigureServices =>
      'Start, stop & configure services';

  @override
  String get mobCronJobsScriptsBootEnvs => 'Cron jobs, scripts & Boot Envs';

  @override
  String get mobGeneralKeysApi => 'General, Keys & API';

  @override
  String get mobTimezoneNtpApiKeysCompat => 'Timezone, NTP, API keys & compat';

  @override
  String get mobReadOnlySafetyLock => 'Read-Only Safety Lock';

  @override
  String get mobAlwaysPreviewLowRiskRpc => 'Always Preview Low-Risk RPC';

  @override
  String get mobWhenOffReversibleActionsRun =>
      'When off, quick reversible actions run directly with a details link.';

  @override
  String get mobPausesInBackgroundToSave =>
      'Pauses in background to save battery; alert push stays active';

  @override
  String get mobSavedServersTrustedCertificatesTofu =>
      'Saved Servers & Trusted Certificates (TOFU)';

  @override
  String get mobRestoreAllPoolShareApp =>
      'Restore all pool, share & app cards to default collapsed state';

  @override
  String get mobAllCardFoldStatesHave => 'All card fold states have been reset';

  @override
  String get mobLanDirect => 'LAN Direct';

  @override
  String get mobRemoteTls => 'Remote TLS';

  @override
  String get mobLocalSandbox => 'Local Sandbox';

  @override
  String get mobOffline => 'Offline';

  @override
  String get mobProModeTapForSimple => 'Pro Mode (Tap for Simple Mode)';

  @override
  String get mobSimpleModeTapForPro => 'Simple Mode (Tap for Pro Mode)';

  @override
  String get mobProMode => 'Pro Mode';

  @override
  String get mobSimpleMode => 'Simple Mode';

  @override
  String get mobPro => 'Pro';

  @override
  String get mobSimple => 'Simple';

  @override
  String get mobHome => 'Home';

  @override
  String get mobPools => 'Pools';

  @override
  String get mobDatasets => 'Datasets';

  @override
  String get mobProtection => 'Protection';

  @override
  String get mobBackup => 'Backup';

  @override
  String mobDriveSContainAnExisting(String p0) {
    return '$p0 drive(s) contain an existing exported ZFS pool ready to import.';
  }

  @override
  String get mobImport => 'Import';

  @override
  String get mobManage => 'Manage';

  @override
  String opsApiSchemaDriftGuardWrite(String p0) {
    return 'API Schema Drift Guard ($p0 write RPC(s) auto-locked)';
  }

  @override
  String opsBreakingSchemaDifferencesWereDetected(String p0) {
    return 'Breaking schema differences were detected on $p0; affected write actions are locked to prevent malformed requests:';
  }

  @override
  String get opsOpenNativeTruenasWebui => 'Open Native TrueNAS WebUI';

  @override
  String get opsScanning => 'Scanning…';

  @override
  String get opsPending => 'Pending';

  @override
  String opsLocked(String p0) {
    return '$p0 Locked';
  }

  @override
  String get opsRoScopeOk => 'RO Scope OK';

  @override
  String get opsCompatible => 'Compatible';

  @override
  String opsOkRbacHiddenLockedRead(String p0, String p1, String p2, String p3) {
    return '$p0 · $p1 OK / $p2 RBAC-hidden / $p3 Locked (read-only account scope)';
  }

  @override
  String opsOkNoticeLocked(String p0, String p1, String p2, String p3) {
    return '$p0 · $p1 OK / $p2 Notice / $p3 Locked';
  }

  @override
  String get opsIntrospectsYourConnectedTruenasJson =>
      'Introspects your connected TrueNAS JSON Schema locally and auto-locks breaking write RPCs';

  @override
  String get opsLiveTruenasApiCompatibilityMatrix =>
      'Live TrueNAS API Compatibility Matrix';

  @override
  String opsConnectedWithAReadOnly(String p0) {
    return 'Connected with a read-only / restricted TrueNAS account: core.get_methods omits write RPCs by RBAC policy. Items marked \"RBAC\" are NOT incompatible with $p0; sign in as Full Admin to audit write schemas.';
  }

  @override
  String opsRbac(String p0) {
    return 'RBAC ($p0)';
  }

  @override
  String get opsReScanSchema => 'Re-scan Schema';

  @override
  String opsLastScanError(String p0) {
    return 'Last scan error: $p0';
  }

  @override
  String get opsNoMethodsMatchTheSelected =>
      'No methods match the selected filter.';

  @override
  String opsTriggeredCronJob(String p0) {
    return 'Triggered cron job \"$p0\"';
  }

  @override
  String opsDeletedCronJob(String p0) {
    return 'Deleted cron job \"$p0\"';
  }

  @override
  String opsDeletedInitShutdownScript(String p0) {
    return 'Deleted init/shutdown script \"$p0\"';
  }

  @override
  String opsSetAsNextBootEnvironment(String p0) {
    return 'Set \"$p0\" as next boot environment';
  }

  @override
  String opsLockedAgainstPruning(String p0) {
    return 'Locked \"$p0\" against pruning';
  }

  @override
  String opsUnlocked(String p0) {
    return 'Unlocked \"$p0\"';
  }

  @override
  String opsCloneBootEnvironment(String p0) {
    return 'Clone Boot Environment \"$p0\"';
  }

  @override
  String get opsNewBootEnvironmentName => 'New Boot Environment Name';

  @override
  String opsClonedBootEnvironment(String p0) {
    return 'Cloned boot environment \"$p0\"';
  }

  @override
  String opsDeletedBootEnvironment(String p0) {
    return 'Deleted boot environment \"$p0\"';
  }

  @override
  String get opsStartedBootPoolIntegrityScrub =>
      'Started boot-pool integrity scrub';

  @override
  String get opsRetry => 'Retry';

  @override
  String opsCronJobs(String p0) {
    return '$p0 Cron Jobs';
  }

  @override
  String opsInitScripts(String p0) {
    return '$p0 Init Scripts';
  }

  @override
  String opsBootEnvs(String p0) {
    return '$p0 Boot Envs';
  }

  @override
  String get opsRefreshAutomationBoot => 'Refresh automation & boot';

  @override
  String get opsScheduledCronJobs => 'Scheduled Cron Jobs';

  @override
  String opsJobSCustomCommandsRun(String p0) {
    return '$p0 job(s) · Custom commands, Run Now, and mail silence toggles';
  }

  @override
  String get opsNoCustomCronJobsConfigured => 'No custom cron jobs configured.';

  @override
  String get opsPaused => 'Paused';

  @override
  String get opsPauseCronJob => 'Pause cron job';

  @override
  String get opsEnableCronJob => 'Enable cron job';

  @override
  String get opsRunNow => 'Run Now';

  @override
  String opsUser(String p0) {
    return 'User: $p0';
  }

  @override
  String get opsHideStdout => 'Hide stdout';

  @override
  String get opsMailStdout => 'Mail stdout';

  @override
  String get opsAddCronJob => 'Add Cron Job';

  @override
  String get opsInitShutdownScripts => 'Init / Shutdown Scripts';

  @override
  String opsScriptSPreinitPostinitShutdown(String p0) {
    return '$p0 script(s) · PREINIT / POSTINIT / SHUTDOWN lifecycle hooks';
  }

  @override
  String get opsNoInitOrShutdownScripts => 'No init or shutdown scripts yet.';

  @override
  String get opsPreinit => 'PREINIT';

  @override
  String get opsShutdown => 'SHUTDOWN';

  @override
  String get opsPostinit => 'POSTINIT';

  @override
  String opsTimeoutS(String p0) {
    return 'Timeout ${p0}s';
  }

  @override
  String get opsAddInitShutdownScript => 'Add Init/Shutdown Script';

  @override
  String get opsBootEnvironmentsBootPool => 'Boot Environments & Boot Pool';

  @override
  String opsBootSnapshotSForInstant(String p0, String p1, String p2) {
    return '$p0 $p1 · $p2 boot snapshot(s) for instant OS rollback';
  }

  @override
  String get opsScrubBootPool => 'Scrub Boot Pool';

  @override
  String get opsActive => 'Active';

  @override
  String get opsOnReboot => 'On Reboot';

  @override
  String get opsKept => 'Kept';

  @override
  String get opsHistory => 'History';

  @override
  String get opsActiveNow => 'Active Now';

  @override
  String get opsNextReboot => 'Next Reboot';

  @override
  String get opsProtectedKeep => 'Protected (Keep)';

  @override
  String get opsActivateOnReboot => 'Activate on Reboot';

  @override
  String get opsUnlock => 'Unlock';

  @override
  String get opsKeepLock => 'Keep / Lock';

  @override
  String get opsClone => 'Clone';

  @override
  String get opsDeleteHistoricalBootEnvironment =>
      'Delete historical boot environment';

  @override
  String get opsActiveNextBootOrKept =>
      'Active, next-boot, or kept boot environments cannot be deleted';

  @override
  String get opsCronJobSaved => 'Cron job saved';

  @override
  String get opsEditCronJob => 'Edit Cron Job';

  @override
  String get opsDescription => 'Description';

  @override
  String get opsEGDailyCacheCleanup => 'e.g. Daily cache cleanup';

  @override
  String get opsShellCommand => 'Shell Command';

  @override
  String get opsCommandIsRequired => 'Command is required';

  @override
  String get opsRunAsUser => 'Run As User';

  @override
  String get opsSchedulePresets => 'Schedule Presets';

  @override
  String get opsHourly => 'Hourly';

  @override
  String get opsDaily0300 => 'Daily 03:00';

  @override
  String get opsSundays0200 => 'Sundays 02:00';

  @override
  String get opsMin => 'Min';

  @override
  String get opsHr => 'Hr';

  @override
  String get opsDom => 'DoM';

  @override
  String get opsMon => 'Month';

  @override
  String get opsDow => 'DoW';

  @override
  String get opsCronJobEnabled => 'Enable this cron job';

  @override
  String get opsHideStdoutAvoidAlertMail =>
      'Hide stdout (avoid alert mail spam)';

  @override
  String get opsHideStderr => 'Hide stderr';

  @override
  String get opsInitShutdownScriptSaved => 'Init/Shutdown script saved';

  @override
  String get opsEditInitShutdownScript => 'Edit Init / Shutdown Script';

  @override
  String get opsUsefulQuickTemplates => 'Useful Quick Templates';

  @override
  String get opsEnableWakeOnLanOn => 'Enable Wake-on-LAN on Boot';

  @override
  String get opsEnableWakeOnLan => 'Enable Wake-on-LAN';

  @override
  String get opsTuneVmSwappiness10 => 'Tune vm.swappiness=10';

  @override
  String get opsTriggerPhase => 'Trigger Phase';

  @override
  String get opsPreInitPreinit => 'Pre-Init (PREINIT)';

  @override
  String get opsPostInitPostinit => 'Post-Init (POSTINIT)';

  @override
  String get opsShutdownShutdown => 'Shutdown (SHUTDOWN)';

  @override
  String get opsType => 'Type';

  @override
  String get opsCommandCommand => 'Command (COMMAND)';

  @override
  String get opsScriptFileScript => 'Script File (SCRIPT)';

  @override
  String get opsRequired => 'Required';

  @override
  String get opsScriptPath => 'Script Path';

  @override
  String get opsComment => 'Comment';

  @override
  String get opsPleaseEnterAQuotaGreater =>
      'Please enter a quota greater than 0 GB.';

  @override
  String opsUpdatedPropertiesFor(String p0) {
    return 'Updated properties for \"$p0\".';
  }

  @override
  String get opsPleaseEnterTheEncryptionPassphrase =>
      'Please enter the encryption passphrase or hex key.';

  @override
  String opsEncryptedDatasetUnlockedMounted(String p0) {
    return 'Encrypted dataset \"$p0\" unlocked & mounted!';
  }

  @override
  String opsEncryptedDatasetLocked(String p0) {
    return 'Encrypted dataset \"$p0\" locked.';
  }

  @override
  String get opsUsed => 'Used';

  @override
  String get opsAvail => 'Avail';

  @override
  String get opsEncryptedDatasetLockedUnlockRequired =>
      'Encrypted Dataset Locked (Unlock Required)';

  @override
  String get opsEncryptedDatasetUnlocked => 'Encrypted Dataset Unlocked';

  @override
  String get opsPassphrase => 'Passphrase';

  @override
  String get opsHexKey => 'Hex Key';

  @override
  String get opsEncryptionPassphrase => 'Encryption Passphrase';

  @override
  String get ops64CharHexEncryptionKey => '64-Char Hex Encryption Key';

  @override
  String get opsAlsoUnlockChildDatasetsRecursively =>
      'Also unlock child datasets recursively';

  @override
  String get opsPreviewUnlock => 'Preview & Unlock';

  @override
  String get opsEncryptionKeyIsLoadedIn =>
      'Encryption key is loaded in TrueNAS RAM; shares and apps can access files.';

  @override
  String get opsLockUnmount => 'Lock & Unmount';

  @override
  String get opsQuotaPerformanceTuning => 'Quota & Performance Tuning';

  @override
  String get opsDescriptionComments => 'Description / Comments';

  @override
  String get opsUnlimitedQuotaSharePoolFree =>
      'Unlimited Quota (Share Pool Free Space)';

  @override
  String get opsDatasetQuotaGb => 'Dataset Quota (GB)';

  @override
  String get opsScenarioPresetsCompressionRecordsize =>
      'Scenario Presets (Compression & Recordsize)';

  @override
  String get opsGeneralLz4128k => 'General (LZ4 • 128K)';

  @override
  String get opsMediaLz41m => 'Media (LZ4 • 1M)';

  @override
  String get opsArchiveZstd128k => 'Archive (ZSTD • 128K)';

  @override
  String get opsDatabaseLz416k => 'Database (LZ4 • 16K)';

  @override
  String get opsCompression => 'Compression';

  @override
  String get opsRecordsize => 'Recordsize';

  @override
  String get opsPreviewSaveDataset => 'Preview & Save Dataset';

  @override
  String get opsEntered60sTestWindowClick =>
      'Entered 60s test window: click \"Keep Changes\" once verified';

  @override
  String get opsGlobalNetworkSettingsUpdated =>
      'Global network settings updated';

  @override
  String opsStagedRemovalOfTestChanges(String p0) {
    return 'Staged removal of \"$p0\" — test changes to apply';
  }

  @override
  String opsDeletedStaticRoute(String p0) {
    return 'Deleted static route $p0';
  }

  @override
  String opsAntiLockoutCountdownSIs(String p0) {
    return 'Anti-lockout countdown (${p0}s) is pinned at the top of the window.';
  }

  @override
  String get opsYouHaveStagedNetworkInterface =>
      'You have staged network interface changes';

  @override
  String get opsChangesAreSafelyStagedWithout =>
      'Changes are safely staged without disrupting traffic. Click \"Test Changes\" to apply with 60-second auto-rollback safety.';

  @override
  String get opsTestChanges60sAutoRollback =>
      'Test Changes (60s Auto-Rollback)';

  @override
  String get opsDiscardDraft => 'Discard Draft';

  @override
  String opsMgmtNic(String p0) {
    return 'Mgmt NIC: $p0';
  }

  @override
  String get opsMgmtConnected => 'Mgmt Connected';

  @override
  String opsInterfaces(String p0) {
    return '$p0 Interfaces';
  }

  @override
  String get opsVmBridgeBr0Wizard => 'VM Bridge br0 Wizard';

  @override
  String get opsNewInterface => 'New Interface';

  @override
  String get opsNetworkInterfacesBridges => 'Network Interfaces & Bridges';

  @override
  String get opsNetworkInterfaceStaticIp => 'Network Interface & Static IP';

  @override
  String opsInterfaceSStaticIpDhcp(String p0) {
    return '$p0 interface(s) · Static IP / DHCP / Bridge with 60s rollback protection';
  }

  @override
  String get opsConfigureStaticLanIpWith =>
      'Configure static LAN IP with 60s auto-rollback protection';

  @override
  String get opsNoIp => 'No IP';

  @override
  String get opsEditInterface => 'Edit Interface';

  @override
  String get opsStaticIp => 'Static IP';

  @override
  String opsMembers(String p0) {
    return 'Members: $p0';
  }

  @override
  String get opsDelete => 'Delete';

  @override
  String get opsGlobalNetworkHostnameDnsGateway =>
      'Global Network (Hostname / DNS / Gateway)';

  @override
  String get opsQuickPublicDnsPresets => 'Quick Public DNS Presets';

  @override
  String get opsAlidns223555 => 'AliDNS (223.5.5.5)';

  @override
  String get opsDnspod119292929 => 'DNSPod (119.29.29.29)';

  @override
  String get opsHostname => 'Hostname';

  @override
  String get opsDomain => 'Domain';

  @override
  String get opsIpv4DefaultGateway => 'IPv4 Default Gateway';

  @override
  String get opsIpv6DefaultGateway => 'IPv6 Default Gateway';

  @override
  String get opsNameserver1 => 'Nameserver 1';

  @override
  String get opsNameserver2 => 'Nameserver 2';

  @override
  String get opsNameserver3Optional => 'Nameserver 3 (optional)';

  @override
  String get opsHttpProxyOptional => 'HTTP Proxy (optional)';

  @override
  String get opsPreviewSaveGlobalConfig => 'Preview & Save Global Config';

  @override
  String get opsStaticRoutes => 'Static Routes';

  @override
  String opsStaticRouteSForMulti(String p0) {
    return '$p0 static route(s) for multi-subnet & gateway routing';
  }

  @override
  String get opsNoCustomStaticRoutesConfigured =>
      'No custom static routes configured.';

  @override
  String get opsEditRoute => 'Edit route';

  @override
  String get opsDeleteRoute => 'Delete route';

  @override
  String get opsAddStaticRoute => 'Add Static Route';

  @override
  String opsStageBridgeEnter60sTest(String p0) {
    return 'Stage Bridge $p0 & Enter 60s Test Window';
  }

  @override
  String opsStagesBridgeOnAndStarts(String p0, String p1) {
    return 'Stages bridge $p0 on $p1 and starts the 60s auto-rollback test window in a single confirmation.';
  }

  @override
  String opsBridgeEntered60sTestWindow(String p0) {
    return 'Bridge $p0 entered 60s test window: click \"Keep Changes\" once verified';
  }

  @override
  String opsBridgeStagedClickTestChanges(String p0) {
    return 'Bridge $p0 staged! Click \"Test Changes (60s Auto-Rollback)\" at the top to apply.';
  }

  @override
  String get opsVmBridgeBr0OneClick => 'VM Bridge (br0) One-Click Wizard';

  @override
  String get opsMigratesYourPhysicalNicIp =>
      'Migrates your physical NIC IP to a bridge so VMs can reach the TrueNAS host seamlessly';

  @override
  String get opsNoPhysicalNetworkInterfacesAvailable =>
      'No physical network interfaces available for bridging.';

  @override
  String get opsPhysicalNicToBridge => 'Physical NIC to Bridge';

  @override
  String get opsNewBridgeName => 'New Bridge Name';

  @override
  String get opsMustStartWithBrFollowed =>
      'Must start with br followed by digits (e.g. br0)';

  @override
  String get opsBridgeStaticIpv4 => 'Bridge Static IPv4';

  @override
  String get opsEnter60sAntiLockoutTest =>
      'Enter 60s anti-lockout test window immediately (single confirmation)';

  @override
  String get opsTruenasAutomaticallyRollsBackIf =>
      'TrueNAS automatically rolls back if you do not click \"Keep Changes\" within 60 seconds.';

  @override
  String get opsReviewStart60sTest => 'Review & Start 60s Test';

  @override
  String get opsPreviewStageBridge => 'Preview & Stage Bridge';

  @override
  String opsStagedClickTestChangesAt(String p0) {
    return 'Staged \"$p0\" — click \"Test Changes\" at the top to apply';
  }

  @override
  String opsEdit(String p0) {
    return 'Edit $p0';
  }

  @override
  String get opsCreateVirtualInterface => 'Create Virtual Interface';

  @override
  String get opsChangesAreStagedSafelyBefore =>
      'Changes are staged safely before 60-second test commit';

  @override
  String get opsInterfaceType => 'Interface Type';

  @override
  String get opsInterfaceName => 'Interface Name';

  @override
  String get opsEnableIpv4Dhcp => 'Enable IPv4 DHCP';

  @override
  String get opsEnableIpv6AutoSlaac => 'Enable IPv6 Auto (SLAAC)';

  @override
  String get opsStaticIpAliasesOneCidr =>
      'Static IP Aliases (one CIDR per line)';

  @override
  String get opsStandard1500Jumbo9000 => 'Standard 1500, Jumbo 9000';

  @override
  String get opsVlanParentInterface => 'VLAN Parent Interface';

  @override
  String get opsVlanTag14094 => 'VLAN Tag (1-4094)';

  @override
  String get opsEnterAValidVlanTag => 'Enter a valid VLAN tag (1-4094)';

  @override
  String get opsBridgeMembers => 'Bridge Members';

  @override
  String get opsPreviewStage => 'Preview & Stage';

  @override
  String get opsStaticRouteSaved => 'Static route saved';

  @override
  String get opsEditStaticRoute => 'Edit Static Route';

  @override
  String get opsDestinationCidr => 'Destination (CIDR)';

  @override
  String get opsGatewayIp => 'Gateway IP';

  @override
  String get opsDescriptionOptional => 'Description (optional)';

  @override
  String get opsPleaseFillInBothFrom =>
      'Please fill in both From Email and Outgoing SMTP Server.';

  @override
  String get opsEmailAlertNotificationSettingsSaved =>
      'Email & alert notification settings saved! Click \"Send Test Email\" to verify.';

  @override
  String get opsTestEmailSentSuccessfullyCheck =>
      'Test email sent successfully! Check your inbox.';

  @override
  String get opsAddAlertClassPolicyRule => 'Add Alert Class Policy Rule';

  @override
  String get opsChooseACommonTruenasAlert =>
      'Choose a common TrueNAS alert class or enter one manually to customize frequency (e.g. NEVER to mute noisy notices).';

  @override
  String get opsAlertClassName => 'Alert Class Name';

  @override
  String get opsNotificationFrequency => 'Notification Frequency';

  @override
  String get opsImmediately => 'Immediately';

  @override
  String get opsDaily => 'Daily';

  @override
  String get opsNeverMute => 'Never (Mute)';

  @override
  String get opsSeverityLevel => 'Severity Level';

  @override
  String opsAlertClassPolicyForSaved(String p0) {
    return 'Alert class policy for \"$p0\" saved.';
  }

  @override
  String get opsLoadingTruenasMailAlertSettings =>
      'Loading TrueNAS mail & alert settings…';

  @override
  String get opsAlertDeliveryPipelineCheck3 =>
      'Alert Delivery Pipeline Check (3 Steps)';

  @override
  String get opsOutboundSmtp => 'Outbound SMTP';

  @override
  String get opsAdminRecipient => 'Admin Recipient';

  @override
  String opsAlertChannelsOn(String p0) {
    return 'Alert Channels ($p0 on)';
  }

  @override
  String get opsSystemEmailSmtpAdminRecipient =>
      'System Email (SMTP) & Admin Recipient';

  @override
  String get opsEmailAlertsSetup3In => 'Email Alerts Setup (3-in-1)';

  @override
  String opsAlertEmailReady(String p0) {
    return 'Alert email ready: $p0';
  }

  @override
  String get opsNotConfiguredPickProviderSet =>
      'Not configured • Pick provider & set up in 1 minute';

  @override
  String get opsConfigured => 'Configured';

  @override
  String get opsSetupNeeded => 'Setup Needed';

  @override
  String get opsQuickSmtpProviderPresets => 'Quick SMTP Provider Presets';

  @override
  String get opsFromEmailAddress => 'From Email Address';

  @override
  String get opsOutgoingSmtpServer => 'Outgoing SMTP Server';

  @override
  String get opsPort => 'Port';

  @override
  String get opsTransportSecurity => 'Transport Security';

  @override
  String get opsUseSmtpAuthentication => 'Use SMTP Authentication';

  @override
  String get opsSmtpUsername => 'SMTP Username';

  @override
  String get opsSmtpPasswordAppPassword => 'SMTP Password / App Password';

  @override
  String get opsEmailAppPasswordAuthCode => 'Email App Password / Auth Code';

  @override
  String get opsSavedLeaveBlankToKeep => 'Saved (leave blank to keep existing)';

  @override
  String get opsFromDisplayNameFromname => 'From Display Name (fromname)';

  @override
  String get opsAdminAlertRecipientEmail => 'Admin Alert Recipient Email';

  @override
  String get opsAlsoUpdateCurrentAdminAccount =>
      'Also update current admin account email so system alerts know where to deliver';

  @override
  String get opsAutomaticallyCreateEnableAnEmail =>
      'Automatically create & enable an Email alert channel (WARNING+)';

  @override
  String get opsPreviewSaveEmail => 'Preview & Save Email';

  @override
  String get opsUpsPowerOutageProtection => 'UPS Power Outage Protection';

  @override
  String opsUpsActiveSafeAutoShutdown(String p0) {
    return 'UPS active ($p0) — safe auto-shutdown armed.';
  }

  @override
  String get opsConnectAUsbUpsApc =>
      'Connect a USB UPS (APC/CyberPower/Eaton) so TrueNAS shuts down safely on outages.';

  @override
  String get opsConfigure => 'Configure';

  @override
  String get opsSetUpUps => 'Set Up UPS';

  @override
  String get opsAlertNotificationChannels => 'Alert Notification Channels';

  @override
  String opsChannelSEnabledEmailTelegram(String p0, String p1) {
    return '$p0 channel(s), $p1 enabled (Email / Telegram / Slack)';
  }

  @override
  String get opsKeepAtLeast1Channel =>
      'Keep at least 1 channel enabled so drive faults or pool degradation never go unnoticed.';

  @override
  String get opsAddChannel => 'Add Channel';

  @override
  String get opsNoExternalAlertServicesConfigured =>
      'No external alert services configured yet.';

  @override
  String get opsDisabled => 'Disabled';

  @override
  String get opsChannelAttributes => 'Channel attributes';

  @override
  String opsTestAlertDeliveredTo(String p0) {
    return 'Test alert delivered to \"$p0\"!';
  }

  @override
  String get opsTest => 'Test';

  @override
  String opsDeletedAlertService(String p0) {
    return 'Deleted alert service \"$p0\".';
  }

  @override
  String get opsAdvancedAlertClassRulesMuting =>
      'Advanced: Alert Class Rules & Muting';

  @override
  String get opsUsingTruenasDefaultsForAll =>
      'Using TrueNAS defaults for all alert classes';

  @override
  String opsCustomAlertClassOverrideS(String p0) {
    return '$p0 custom alert class override(s)';
  }

  @override
  String get opsOverrideSeverityOrDeliveryPolicy =>
      'Override severity or delivery policy for specific TrueNAS alert classes (e.g. DAILY or NEVER).';

  @override
  String get opsAddRule => 'Add Rule';

  @override
  String get opsResetToDefault => 'Reset to default';

  @override
  String opsResetToDefaultPolicy(String p0) {
    return 'Reset \"$p0\" to default policy.';
  }

  @override
  String get opsInvalidCustomAttributesJson =>
      'Invalid custom attributes JSON.';

  @override
  String get opsPleaseEnterAChannelName => 'Please enter a channel name.';

  @override
  String opsAlertChannelSaved(String p0) {
    return 'Alert channel \"$p0\" saved.';
  }

  @override
  String get opsAddAlertNotificationChannel => 'Add Alert Notification Channel';

  @override
  String get opsEditAlertNotificationChannel =>
      'Edit Alert Notification Channel';

  @override
  String get opsChannelName => 'Channel Name';

  @override
  String get opsEGHomeTelegramBot => 'e.g. Home Telegram Bot';

  @override
  String get opsServiceType => 'Service Type';

  @override
  String get opsMinimumAlertLevel => 'Minimum Alert Level';

  @override
  String get opsEnableThisChannel => 'Enable this channel';

  @override
  String get opsOverrideRecipientEmailOptional =>
      'Override Recipient Email (optional)';

  @override
  String get opsTelegramBotToken => 'Telegram Bot Token';

  @override
  String get opsChatIdsCommaSeparated => 'Chat IDs (comma-separated)';

  @override
  String get opsServiceAttributesJson => 'Service Attributes (JSON)';

  @override
  String get opsViewRpc => 'View RPC';

  @override
  String opsOperationFailed(String p0) {
    return 'Operation failed: $p0';
  }

  @override
  String opsScrubScheduleForSaved(String p0) {
    return 'Scrub schedule for \"$p0\" saved.';
  }

  @override
  String opsRemovedScrubScheduleFor(String p0) {
    return 'Removed scrub schedule for \"$p0\".';
  }

  @override
  String opsPoolMaintenance(String p0) {
    return 'Pool Maintenance: $p0';
  }

  @override
  String get opsScheduledScrubChecksSsdAuto =>
      'Scheduled Scrub checks, SSD Auto-TRIM & pool lifecycle';

  @override
  String get opsScheduledIntegrityCheckZfsScrub =>
      'Scheduled Integrity Check (ZFS Scrub)';

  @override
  String get opsNoScheduleConfiguredYet => 'No schedule configured yet';

  @override
  String get opsScrubNotConfigured => 'Off';

  @override
  String get opsEnableScheduledScrub => 'Enable Scheduled Scrub';

  @override
  String get opsAutomaticallyVerifiesChecksumsAndRepairs =>
      'Automatically verifies checksums and repairs silent bit-rot using ZFS redundancy.';

  @override
  String get opsMonthly1st0300Rec => 'Monthly 1st 03:00 (Rec.)';

  @override
  String get opsBiWeeklySun0300 => 'Bi-weekly Sun 03:00';

  @override
  String get opsWeeklySun0300 => 'Weekly Sun 03:00';

  @override
  String get opsCustomCron => 'Custom Cron';

  @override
  String get opsThresholdDays => 'Threshold Days';

  @override
  String get opsHour => 'Hour';

  @override
  String get opsCreateScrubSchedule => 'Create Scrub Schedule';

  @override
  String get opsSaveScrubSchedule => 'Save Scrub Schedule';

  @override
  String get opsDeleteSchedule => 'Delete Schedule';

  @override
  String get opsSsdAutoTrimZfsAutotrim => 'SSD Auto-TRIM (ZFS autotrim)';

  @override
  String get opsEnabledOnReclaimsFreedSsd =>
      'Enabled (ON) • Reclaims freed SSD blocks';

  @override
  String get opsDisabledOff => 'Disabled (OFF)';

  @override
  String opsAllSsdNvmePoolDetected(String p0) {
    return 'All-SSD/NVMe pool detected ($p0 drive(s)). Enabling Auto-TRIM is recommended for sustained write speed & wear leveling.';
  }

  @override
  String opsAllHddPoolDetectedDrive(String p0) {
    return 'All-HDD pool detected ($p0 drive(s)). Spinning HDDs do not benefit from TRIM; keep OFF.';
  }

  @override
  String get opsManagesSsdTrimNativelyVia =>
      'Manages SSD TRIM natively via the ZFS pool autotrim property.';

  @override
  String get opsEnablePoolAutoTrimAutotrim =>
      'Enable Pool Auto-TRIM (autotrim=ON)';

  @override
  String get opsRecommendedCarePackAppliedAuto =>
      'Recommended Care Pack applied! Auto-maintenance is now active.';

  @override
  String get opsOneClickRecommendedCarePack =>
      'One-Click Recommended Care Pack';

  @override
  String get opsApply4SetAndForget =>
      'Apply 4 set-and-forget maintenance & security baselines in one previewed batch';

  @override
  String get opsClose => 'Close';

  @override
  String opsPreviewApply(String p0) {
    return 'Preview & Apply ($p0)';
  }

  @override
  String get opsAll4CoreMaintenanceSafeguards =>
      'All 4 core maintenance safeguards are already active!';

  @override
  String get opsRecommended => 'Recommended';

  @override
  String get opsNew2faTotpSecretIssued =>
      'New 2FA TOTP secret issued! Scan the QR code and verify a 6-digit code.';

  @override
  String get ops6DigitCodeDidNot =>
      '6-digit code did not match. Ensure phone and NAS clocks (NTP) are synced and retry.';

  @override
  String get opsGlobalTruenas2faIsNow => 'Global TrueNAS 2FA is now ENABLED!';

  @override
  String get opsGlobalTruenas2faDisabled => 'Global TrueNAS 2FA disabled.';

  @override
  String opsCleared2faSecretFor(String p0) {
    return 'Cleared 2FA secret for \"$p0\".';
  }

  @override
  String get opsLoadingTwoFactorAuthenticationStatus =>
      'Loading Two-Factor Authentication status…';

  @override
  String get opsAdministratorTwoFactorAuth2fa =>
      'Administrator Two-Factor Auth (2FA / TOTP)';

  @override
  String get opsGlobal2faIsActivePassword =>
      'Global 2FA is ACTIVE: password logins require a 6-digit TOTP code (API keys continue working).';

  @override
  String get opsGlobal2faIsCurrentlyOff =>
      'Global 2FA is currently OFF. Follow the 3-step anti-lockout guide below to enable it safely.';

  @override
  String get opsDisableGlobal2fa => 'Disable Global 2FA';

  @override
  String get opsAntiLockout2faSetupWizard => 'Anti-Lockout 2FA Setup Wizard';

  @override
  String get ops6DigitCodeVerifiedReady =>
      '6-digit code verified • Ready to enable';

  @override
  String get opsScanQrVerify6Digit => 'Scan QR & verify 6-digit code';

  @override
  String get opsWorksWithGoogleApplePasswords =>
      'Works with Google, Apple Passwords, 1Password, Bitwarden';

  @override
  String opsStep1GeneratePersonalTotp(String p0) {
    return 'Step 1: Generate Personal TOTP Secret for \"$p0\"';
  }

  @override
  String get opsRotateRegenerateQrSecret => 'Rotate / Regenerate QR Secret';

  @override
  String get opsGenerateMy2faQrCode => 'Generate My 2FA QR Code';

  @override
  String get opsClearPersonalSecret => 'Clear Personal Secret';

  @override
  String get opsScanThisLocallyGeneratedQr =>
      'Scan this locally generated QR code with your authenticator app';

  @override
  String get opsRevealSetupKey => 'Reveal Setup Key';

  @override
  String get opsCopiedBase32SetupKey => 'Copied Base32 setup key';

  @override
  String get opsCopyKey => 'Copy Key';

  @override
  String get opsStep2Verify6Digit =>
      'Step 2: Verify 6-Digit Code (Anti-Lockout Guard)';

  @override
  String get ops6DigitTotpCode => '6-Digit TOTP Code';

  @override
  String get opsVerifyCode => 'Verify Code';

  @override
  String get opsCodeVerifiedYourAuthenticatorIs =>
      'Code verified! Your authenticator is in sync — safe to enable global 2FA.';

  @override
  String get opsStep3ActivateGlobalTruenas =>
      'Step 3: Activate Global TrueNAS 2FA';

  @override
  String get opsClockToleranceWindowRecommended1 =>
      'Clock Tolerance Window (Recommended: 1)';

  @override
  String get opsAlsoRequire2faForSsh => 'Also require 2FA for SSH logins';

  @override
  String get opsCompleteStep2CodeVerification =>
      'Complete Step 2 code verification before enabling global 2FA (anti-lockout protection).';

  @override
  String get opsGenerateAndVerifyAPersonal =>
      'Generate and verify a personal 2FA QR secret in Step 1 first.';

  @override
  String get opsSave2faSettings => 'Save 2FA Settings';

  @override
  String get opsPreviewEnableGlobal2fa => 'Preview & Enable Global 2FA';

  @override
  String get opsSystemBasics => 'System Basics';

  @override
  String get opsForceHttpsOn => 'Force HTTPS ON';

  @override
  String get opsHttpAllowed => 'HTTP Allowed';

  @override
  String get opsHostRebootAndSafeShutdown =>
      'Host reboot and safe shutdown are consolidated in the top Server Switcher menu (and General & API in Pro Mode).';

  @override
  String get opsPleaseChooseAValidUps =>
      'Please choose a valid UPS driver from the list.';

  @override
  String get opsUpsPowerProtectionSettingsSaved =>
      'UPS power protection settings saved!';

  @override
  String get opsUpsPowerProtectionSettings => 'UPS Power Protection Settings';

  @override
  String get opsLocalUsbMaster => 'Local USB (Master)';

  @override
  String get opsRemoteNutSlave => 'Remote NUT (Slave)';

  @override
  String get opsCommonBrandQuickFilter => 'Common Brand Quick Filter';

  @override
  String get opsSantakNutdrvQx => 'Santak (nutdrv_qx)';

  @override
  String get opsSearchUpsDriver => 'Search UPS Driver';

  @override
  String get opsUpsDriver => 'UPS Driver';

  @override
  String get opsPortHostnameAutoForUsb => 'Port / Hostname (auto for USB)';

  @override
  String get opsRemoteNutServerHostIp => 'Remote NUT Server Host / IP';

  @override
  String get opsRemotePort => 'Remote Port';

  @override
  String get opsPowerOutageShutdownMode => 'Power Outage Shutdown Mode';

  @override
  String get opsOnLowBatteryLowbatt => 'On Low Battery (LOWBATT)';

  @override
  String get opsAfterNSecondsOnBattery => 'After N Seconds on Battery (BATT)';

  @override
  String get opsShutdownTimerSeconds => 'Shutdown Timer (seconds)';

  @override
  String get opsIdentifier => 'Identifier';

  @override
  String get opsMonitorUser => 'Monitor User';

  @override
  String get opsMonitorPasswordBlankToKeep =>
      'Monitor Password (blank to keep)';

  @override
  String get opsPowerOffUpsAfterShutdown => 'Power Off UPS After Shutdown';

  @override
  String get opsEnableAtBootAndStart =>
      'Enable at boot and start UPS service after saving';

  @override
  String get opsPreviewSaveUps => 'Preview & Save UPS';

  @override
  String get opsSshSecuritySettingsUpdated => 'SSH security settings updated.';

  @override
  String get opsSshServiceHardening => 'SSH Service Hardening';

  @override
  String get opsSshTcpPort => 'SSH TCP Port';

  @override
  String get opsAllowPasswordAuthentication => 'Allow Password Authentication';

  @override
  String get opsDisableForKeyOnlySsh =>
      'Disable for key-only SSH login to block brute-force attacks.';

  @override
  String get opsAntiLockoutGuardNoSsh =>
      'Anti-Lockout Guard: No SSH Public Key Detected';

  @override
  String opsAccountHasNoSshPublic(String p0) {
    return 'Account \"$p0\" has no SSH public key. Disabling password login right now will lock out SSH access.';
  }

  @override
  String get opsIUnderstandTheLockoutRisk =>
      'I understand the lockout risk and still want to disable SSH password auth';

  @override
  String get opsSshAccessIsGovernedPer =>
      'SSH access is governed per user and through password_login_groups.';

  @override
  String get opsAllowTcpPortForwarding => 'Allow TCP Port Forwarding';

  @override
  String get opsPreviewSaveSsh => 'Preview & Save SSH';

  @override
  String get opsGlobalSmbSettingsSaved => 'Global SMB settings saved.';

  @override
  String get opsGlobalSmbSettings => 'Global SMB Settings';

  @override
  String get opsNetbiosName => 'NetBIOS Name';

  @override
  String get opsWorkgroup => 'Workgroup';

  @override
  String get opsEnableAppleSmb23Extensions => 'Enable Apple SMB2/3 Extensions';

  @override
  String get opsEnableSmbMultichannel => 'Enable SMB Multichannel';

  @override
  String get opsAggregatesMultipleNicPathsFor =>
      'Aggregates multiple NIC paths for higher SMB throughput.';

  @override
  String get opsMinimumSmbProtocol => 'Minimum SMB Protocol';

  @override
  String get opsSmb2IsRecommendedSmb1Is =>
      'SMB2 is recommended; SMB1 is insecure and SMB3 may block legacy devices.';

  @override
  String get opsSmb2Recommended => 'SMB2 (Recommended)';

  @override
  String get opsSmb3ModernClientsOnly => 'SMB3 (Modern clients only)';

  @override
  String get opsSmb1LegacyUnsafe => 'SMB1 (Legacy · Unsafe)';

  @override
  String get opsEnableLegacySmb1SupportUnsafe =>
      'Enable Legacy SMB1 Support (Unsafe)';

  @override
  String get opsPreviewSaveSmb => 'Preview & Save SMB';

  @override
  String get opsGlobalNfsSettingsSaved => 'Global NFS settings saved.';

  @override
  String get opsGlobalNfsSettings => 'Global NFS Settings';

  @override
  String get opsEnableNfsv4Protocol => 'Enable NFSv4 Protocol';

  @override
  String get opsAllowNonRootMount => 'Allow Non-Root Mount';

  @override
  String get opsHelpfulForMacosAndCertain =>
      'Helpful for macOS and certain media players.';

  @override
  String get opsRequireKerberosForNfsv4 => 'Require Kerberos for NFSv4';

  @override
  String get opsPreviewSaveNfs => 'Preview & Save NFS';

  @override
  String get opsAValidTruenasTlsCertificate =>
      'A valid TrueNAS TLS certificate must be selected when FTPS/TLS is enabled.';

  @override
  String get opsFtpSettingsSaved => 'FTP settings saved.';

  @override
  String get opsFtpServiceSettings => 'FTP Service Settings';

  @override
  String get opsMaxClients => 'Max Clients';

  @override
  String get opsAllowLocalUsersOnlyNo =>
      'Allow Local Users Only (No Anonymous)';

  @override
  String get opsEnableFtpsTlsEncryption => 'Enable FTPS (TLS Encryption)';

  @override
  String get opsTlsCertificateForFtps => 'TLS Certificate for FTPS';

  @override
  String get opsNoTlsCertificatesFoundCreate =>
      'No TLS certificates found. Create or import a certificate under System → Security before enabling FTPS.';

  @override
  String get opsPreviewSaveFtp => 'Preview & Save FTP';

  @override
  String get opsNotConfigured => 'Not configured';

  @override
  String opsServiceRestarted(String p0) {
    return 'Service \"$p0\" restarted.';
  }

  @override
  String get opsAutostart => 'Autostart';

  @override
  String get opsManual => 'Manual';

  @override
  String get opsStopService => 'Stop service';

  @override
  String get opsStartService => 'Start service';

  @override
  String get opsAutostartOnTapToTurn => 'Autostart ON (tap to turn off)';

  @override
  String get opsAutostartOffTapToTurn => 'Autostart OFF (tap to turn on)';

  @override
  String get opsRestart => 'Restart';

  @override
  String get opsStartAutomaticallyAtBoot => 'Start Automatically at Boot';

  @override
  String get opsConfigureInWebui => 'Configure in WebUI';

  @override
  String get opsLoadingTruenasSystemServices =>
      'Loading TrueNAS system services…';

  @override
  String get opsTruenasSystemServices => 'TrueNAS System Services';

  @override
  String opsRunningAutostart(String p0, String p1, String p2) {
    return '$p0/$p1 running • $p2 autostart';
  }

  @override
  String get opsMoreBackgroundServices => 'More Background Services';

  @override
  String opsAuxiliarySystemDaemonS(String p0) {
    return '$p0 auxiliary system daemon(s)';
  }

  @override
  String get opsSystemGeneralSettingsSaved => 'System general settings saved!';

  @override
  String get opsAddNtpTimeServer => 'Add NTP Time Server';

  @override
  String get opsNtpServerHostnameIp => 'NTP Server Hostname / IP';

  @override
  String get opsPreferThisServer => 'Prefer this server';

  @override
  String get opsEnableIburst => 'Enable iBurst';

  @override
  String get opsPreviewAdd => 'Preview & Add';

  @override
  String opsAddedNtpServer(String p0) {
    return 'Added NTP server \"$p0\".';
  }

  @override
  String get opsCreateTruenasApiKey => 'Create TrueNAS API Key';

  @override
  String get opsApiKeyName => 'API Key Name';

  @override
  String get opsEGHomepageDashboardBackup =>
      'e.g. Homepage Dashboard / Backup Script';

  @override
  String get opsPreviewIssue => 'Preview & Issue';

  @override
  String opsIssuedApiKey(String p0) {
    return 'Issued API Key \"$p0\"!';
  }

  @override
  String get opsCopyYourNewApiKey => 'Copy Your New API Key Now';

  @override
  String get opsForSecurityThisSecretKey =>
      'For security, this secret key is shown ONLY ONCE and cannot be retrieved again:';

  @override
  String get opsCopiedApiKey => 'Copied API Key';

  @override
  String get opsDone => 'Done';

  @override
  String get opsLoadingGeneralSettingsNtpApi =>
      'Loading general settings, NTP & API keys…';

  @override
  String get opsTruenasSystemGeneralHttps => 'TrueNAS System General & HTTPS';

  @override
  String get opsHttpsForced => 'HTTPS Forced';

  @override
  String get opsSystemTimezone => 'System Timezone';

  @override
  String get opsForceWebuiHttpHttpsRedirect =>
      'Force WebUI HTTP -> HTTPS Redirect (Recommended)';

  @override
  String get opsPreventsAccidentalPlaintextHttpCredential =>
      'Prevents accidental plaintext HTTP credential exposure on your LAN.';

  @override
  String get opsPreviewSaveGeneral => 'Preview & Save General';

  @override
  String get opsNtpTimeSynchronizationServers =>
      'NTP Time Synchronization Servers';

  @override
  String opsNtpServerSConfiguredKeeps(String p0) {
    return '$p0 NTP server(s) configured (keeps 2FA & TLS clocks synced)';
  }

  @override
  String get opsClockDrift30sBreaks2fa =>
      'Clock drift >30s breaks 2FA TOTP codes; keep at least 2 reliable NTP peers.';

  @override
  String get opsAdd => 'Add';

  @override
  String opsRemovedNtpServer(String p0) {
    return 'Removed NTP server \"$p0\".';
  }

  @override
  String get opsApiKeysManager => 'API Keys Manager';

  @override
  String opsIssuedKeySRevokeUnused(String p0) {
    return '$p0 issued key(s) • Revoke unused device keys safely';
  }

  @override
  String get opsCleanUpOldDeviceKeys =>
      'Clean up old device keys or mint dedicated keys for integrations like Homepage.';

  @override
  String get opsNewKey => 'New Key';

  @override
  String get opsNoApiKeysIssuedYet => 'No API keys issued yet.';

  @override
  String get opsCurrent => 'Current';

  @override
  String get opsActiveSessionKeyCannotBe =>
      'Active session key cannot be revoked here';

  @override
  String get opsRevokeKey => 'Revoke key';

  @override
  String opsRevokedApiKey(String p0) {
    return 'Revoked API key \"$p0\".';
  }

  @override
  String get opsNasHostPowerControl => 'NAS Host Power Control';

  @override
  String get opsGracefullyFlushZfsCachesAnd =>
      'Gracefully flush ZFS caches and reboot or shut down TrueNAS (requires hostname confirmation).';

  @override
  String get opsAuditVault => 'Audit & Vault';

  @override
  String get opsAuditBackup => 'Audit & Backup';

  @override
  String get opsNetworkIp => 'Network & IP';

  @override
  String get opsGeneralApi => 'General & API';

  @override
  String get opsAlertsUps => 'Alerts & UPS';

  @override
  String get opsAuditConfigBackup => 'Audit & Config Backup';

  @override
  String get opsSecurityBasics => 'Security & Basics';

  @override
  String opsSwitchedWebuiCertificateTo(String p0) {
    return 'Switched WebUI certificate to \"$p0\"';
  }

  @override
  String opsDeletedUnusedCertificate(String p0) {
    return 'Deleted unused certificate \"$p0\"';
  }

  @override
  String opsDeletedAcmeDnsAuthenticator(String p0) {
    return 'Deleted ACME DNS authenticator \"$p0\"';
  }

  @override
  String opsTlsCertSAcmeDns(String p0, String p1) {
    return '$p0 TLS cert(s) · $p1 ACME DNS authenticator(s)';
  }

  @override
  String get opsWebuiTlsCertificatesAcme => 'WebUI TLS Certificates & ACME';

  @override
  String opsText(String p0) {
    return '$p0';
  }

  @override
  String get opsExpired => 'Expired';

  @override
  String get opsCreateSelfSignedCert => 'Create Self-Signed Cert';

  @override
  String get opsAddAcmeDnsAuth => 'Add ACME DNS Auth';

  @override
  String get opsNoTlsCertificatesReturnedBy =>
      'No TLS certificates returned by server.';

  @override
  String get opsActiveUi => 'Active UI';

  @override
  String opsExpiredD(String p0) {
    return ' · Expired ${p0}d';
  }

  @override
  String get opsUseForWebui => 'Use for WebUI';

  @override
  String get opsActiveWebuiCertificateCannotBe =>
      'Active WebUI certificate cannot be deleted';

  @override
  String get opsDeleteUnusedCert => 'Delete unused cert';

  @override
  String opsAcmeDns01Authenticators(String p0) {
    return 'ACME DNS-01 Authenticators ($p0)';
  }

  @override
  String get opsNoAcmeDns01Authenticators =>
      'No ACME DNS-01 authenticators configured yet.';

  @override
  String get opsDeleteAuthenticator => 'Delete authenticator';

  @override
  String opsCreatedSelfSignedTlsCertificate(String p0) {
    return 'Created self-signed TLS certificate \"$p0\"';
  }

  @override
  String get opsCreateSelfSignedTlsCertificate =>
      'Create Self-Signed TLS Certificate';

  @override
  String get opsReplaceAnExpiredOrExpiring =>
      'Replace an expired or expiring TrueNAS built-in certificate in one step';

  @override
  String get opsCertificateName => 'Certificate Name';

  @override
  String get opsAlphanumericUnderscoreHyphenOnly =>
      'Alphanumeric, underscore, hyphen only';

  @override
  String get opsCommonNameCn => 'Common Name (CN)';

  @override
  String get opsSubjectAlternativeNamesCommaOr =>
      'Subject Alternative Names (comma or newline separated)';

  @override
  String get opsCertificateLifetime => 'Certificate Lifetime';

  @override
  String get ops825Days22Years => '825 days (~2.2 years, Apple/Browser safe)';

  @override
  String get ops3650Days10YearsHomelab =>
      '3650 days (10 years, homelab long-term)';

  @override
  String get opsActivateImmediatelyForTruenasWebui =>
      'Activate immediately for TrueNAS WebUI';

  @override
  String get opsPreviewCreate => 'Preview & Create';

  @override
  String opsSavedAcmeDnsAuthenticator(String p0) {
    return 'Saved ACME DNS authenticator \"$p0\"';
  }

  @override
  String get opsAddAcmeDns01Authenticator => 'Add ACME DNS-01 Authenticator';

  @override
  String get opsAutomatesLetSEncryptDns =>
      'Automates Let\'s Encrypt DNS-01 renewals; secret tokens are masked in Dry-Run';

  @override
  String get opsAuthenticatorName => 'Authenticator Name';

  @override
  String get opsDnsProvider => 'DNS Provider';

  @override
  String get opsCloudflareEmailOptional => 'Cloudflare Email (optional)';

  @override
  String get opsOvhEndpoint => 'OVH Endpoint';

  @override
  String get opsPreviewSave => 'Preview & Save';

  @override
  String get prot321DataProtection => '3-2-1 Data Protection Posture';

  @override
  String get protBackupCloudSync => 'Backup & Cloud Sync';

  @override
  String get prot321BackupWizard => '3-2-1 Backup Wizard';

  @override
  String get protBackupWizard => 'Backup Wizard';

  @override
  String protLocalSnapshots(String p0) {
    return 'Local Snapshots ($p0)';
  }

  @override
  String protCloudSyncRestic(String p0) {
    return 'Cloud Sync & Restic ($p0)';
  }

  @override
  String protCloudBackup(String p0) {
    return 'Cloud Backup ($p0)';
  }

  @override
  String protReplicationRsync(String p0) {
    return 'Replication & Rsync ($p0)';
  }

  @override
  String get protPeriodicSnapshotTasks => 'Periodic Snapshot Tasks';

  @override
  String get protLocalUndoSnapshots => 'Local Undo Snapshots';

  @override
  String protEnabled(int count, int enabled) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return '$_temp0 ($enabled enabled)';
  }

  @override
  String get protNoPeriodicSnapshotTasksYet =>
      'No periodic snapshot tasks yet. Add daily snapshots for critical datasets.';

  @override
  String get protAddSnapshotTask => 'Add Snapshot Task';

  @override
  String get protCloudSyncTasks => 'Cloud Sync Tasks';

  @override
  String get protEncryptedCloudBackup => 'Encrypted Cloud Backup';

  @override
  String protS3B2WebdavSftp(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return 'S3 / Aliyun OSS / B2 / WebDAV / SFTP • $_temp0';
  }

  @override
  String get protNoCloudSyncTasksConfigured =>
      'No Cloud Sync tasks configured yet.';

  @override
  String get protAddCloudSyncTask => 'Add Cloud Sync Task';

  @override
  String get protEncryptedCloudBackupRestic =>
      'Encrypted Cloud Backup (Restic)';

  @override
  String protDeduplicatedEncryptedBackups(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return 'Deduplicated encrypted backups • $_temp0';
  }

  @override
  String get protNoEncryptedCloudBackupTasks =>
      'No encrypted cloud backup tasks yet.';

  @override
  String get protAddEncryptedBackup => 'Add Encrypted Backup';

  @override
  String get protZfsReplicationTasks => 'ZFS Replication Tasks';

  @override
  String protLocalOrSshZfsReplication(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return 'Local or SSH ZFS replication • $_temp0';
  }

  @override
  String get protNoZfsReplicationTasksConfigured =>
      'No ZFS replication tasks configured.';

  @override
  String get protAddReplicationTask => 'Add Replication Task';

  @override
  String get protRsyncSynchronizationTasks => 'Rsync Synchronization Tasks';

  @override
  String protCrossNasFileSynchronization(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return 'Cross-NAS file synchronization • $_temp0';
  }

  @override
  String get protNoRsyncTasksConfigured => 'No Rsync tasks configured.';

  @override
  String get protAddRsyncTask => 'Add Rsync Task';

  @override
  String get protCloudCredentialsSshKeychain =>
      'Cloud Credentials & SSH Keychain';

  @override
  String get protSavedCloudCredentials => 'Saved Cloud Credentials';

  @override
  String protSavedCloudAccountS(String p0) {
    return '$p0 saved cloud account(s)';
  }

  @override
  String get protCloudCredentials => 'Cloud Credentials';

  @override
  String get protAdd => 'Add';

  @override
  String get protCredentialDeleted => 'Credential deleted';

  @override
  String get protSshKeychain => 'SSH Keychain';

  @override
  String get protCopyPublicKey => 'Copy Public Key';

  @override
  String get protPublicKeyCopied => 'Public key copied';

  @override
  String get protSshCredentialDeleted => 'SSH credential deleted';

  @override
  String get protSnapshotTriggered => 'Snapshot triggered';

  @override
  String get protPaused => 'Paused';

  @override
  String get protPauseTask => 'Pause task';

  @override
  String get protEnableTask => 'Enable task';

  @override
  String get protRunNow => 'Run Now';

  @override
  String get protSnapshotTaskDeleted => 'Snapshot task deleted';

  @override
  String get protCloudSyncCompleted => 'Cloud Sync completed';

  @override
  String get protSyncNow => 'Sync Now';

  @override
  String get protCloudSyncAborted => 'Cloud Sync aborted';

  @override
  String get protCloudSyncDeleted => 'Cloud Sync deleted';

  @override
  String get protKeep => 'Keep';

  @override
  String get protEncryptedBackupCompleted => 'Encrypted backup completed';

  @override
  String get protBackupNow => 'Backup Now';

  @override
  String get protCloudBackupDeleted => 'Cloud Backup deleted';

  @override
  String get protReplicationCompleted => 'Replication completed';

  @override
  String get protReplicationDeleted => 'Replication deleted';

  @override
  String get protRsyncCompleted => 'Rsync completed';

  @override
  String get protRsyncTaskDeleted => 'Rsync task deleted';

  @override
  String get protScheduleFrequency => 'Schedule Frequency';

  @override
  String get protWeeklySun => 'Weekly Sun';

  @override
  String get protCustom => 'Custom';

  @override
  String get protHour023Or => 'Hour (0-23 or *)';

  @override
  String get protMinute0059 => 'Minute (00-59)';

  @override
  String get protDowSun => 'DOW (* / sun)';

  @override
  String get protPeriodicSnapshotTaskSaved => 'Periodic snapshot task saved';

  @override
  String get protEditPeriodicSnapshotTask => 'Edit Periodic Snapshot Task';

  @override
  String get protNewPeriodicSnapshotTask => 'New Periodic Snapshot Task';

  @override
  String get protTargetDataset => 'Target Dataset';

  @override
  String get protRetentionLifetime => 'Retention Lifetime';

  @override
  String get protUnit => 'Unit';

  @override
  String get protHours => 'Hours';

  @override
  String get protDays => 'Days';

  @override
  String get protWeeks => 'Weeks';

  @override
  String get protMonths => 'Months';

  @override
  String get protYears => 'Years';

  @override
  String get protRecursiveIncludeChildDatasets =>
      'Recursive (include child datasets)';

  @override
  String get protTaskEnabled => 'Task enabled';

  @override
  String protVerifiedOk(String p0) {
    return 'Verified OK: $p0';
  }

  @override
  String protVerificationFailed(String p0) {
    return 'Verification failed: $p0';
  }

  @override
  String get protCloudStorageCredentialSaved =>
      'Cloud storage credential saved';

  @override
  String get protAccountIdKeyId => 'Account ID / Key ID';

  @override
  String get protAccessKeyId => 'Access Key ID';

  @override
  String get protApplicationKeyRedacted => 'Application Key (redacted)';

  @override
  String get protPasswordRedacted => 'Password (redacted)';

  @override
  String get protSecretAccessKeyRedacted => 'Secret Access Key (redacted)';

  @override
  String get protWebdavUrl => 'WebDAV URL';

  @override
  String get protSftpHost => 'SFTP Host';

  @override
  String get protCustomEndpointOptional => 'Custom Endpoint (optional)';

  @override
  String get protEditCloudCredential => 'Edit Cloud Credential';

  @override
  String get protAddCloudCredential => 'Add Cloud Credential';

  @override
  String get protCredentialName => 'Credential Name';

  @override
  String get protEGBackblazeB2Offsite => 'e.g. Backblaze B2 Offsite';

  @override
  String get protProviderType => 'Provider Type';

  @override
  String get protAmazonS3S3Compatible => 'Amazon S3 / S3-Compatible';

  @override
  String get protWebdav => 'WebDAV';

  @override
  String get protServiceAccountCredentialsJson =>
      'Service Account Credentials JSON';

  @override
  String get protWebdavVendor => 'WebDAV Vendor';

  @override
  String get protRegionOptional => 'Region (optional)';

  @override
  String get protVerifyConnection => 'Verify Connection';

  @override
  String get protPleaseAddACloudCredential =>
      'Please add a cloud credential first';

  @override
  String get protCloudSyncTaskSaved => 'Cloud Sync task saved';

  @override
  String get protEditCloudSyncTask => 'Edit Cloud Sync Task';

  @override
  String get protNewCloudSyncTask => 'New Cloud Sync Task';

  @override
  String get protTaskDescription => 'Task Description';

  @override
  String get protEGPhotosOffsiteSync => 'e.g. Photos Offsite Sync';

  @override
  String get protNoCloudStorageAccountYet =>
      'No cloud storage account yet — add & verify one inline right here.';

  @override
  String get protAddAccount => 'Add Account';

  @override
  String get protCloudAccount => 'Cloud Account';

  @override
  String get protAddVerifyAccount => 'Add & Verify Account';

  @override
  String get protLocalPath => 'Local Path';

  @override
  String get protBucketIfS3B2 => 'Bucket (if S3/B2)';

  @override
  String get protRemoteFolder => 'Remote Folder';

  @override
  String get protDirection => 'Direction';

  @override
  String get protPushUpload => 'PUSH (Upload)';

  @override
  String get protPullDownload => 'PULL (Download)';

  @override
  String get protCopySafe => 'COPY (Safe)';

  @override
  String get protSyncMirror => 'SYNC (Mirror)';

  @override
  String get protMove => 'MOVE';

  @override
  String get protClientSideEncryption => 'Client-side Encryption';

  @override
  String get protEncryptFilesBeforeLeavingTruenas =>
      'Encrypt files before leaving TrueNAS';

  @override
  String get protEncryptionPasswordRedacted => 'Encryption Password (redacted)';

  @override
  String get protEncryptionSaltOptional => 'Encryption Salt (optional)';

  @override
  String get protResticBackupRequiresAnEncryption =>
      'Restic backup requires an encryption password';

  @override
  String get protEncryptedCloudBackupSaved => 'Encrypted Cloud Backup saved';

  @override
  String get protEditEncryptedCloudBackup => 'Edit Encrypted Cloud Backup';

  @override
  String get protNewEncryptedCloudBackup => 'New Encrypted Cloud Backup';

  @override
  String get protDescription => 'Description';

  @override
  String get protCloudCredential => 'Cloud Credential';

  @override
  String get protSourcePath => 'Source Path';

  @override
  String get protBucket => 'Bucket';

  @override
  String get protRepoFolder => 'Repo Folder';

  @override
  String get protKeepLast => 'Keep Last';

  @override
  String get protSshKeychainCredentialSaved => 'SSH keychain credential saved';

  @override
  String get protAddSshKeychainCredential => 'Add SSH Keychain Credential';

  @override
  String get protSshKeyPair => 'SSH Key Pair';

  @override
  String get protSshConnection => 'SSH Connection';

  @override
  String get protGenerateKeyPair => 'Generate Key Pair';

  @override
  String get protPublicKey => 'Public Key';

  @override
  String get protPrivateKeyRedacted => 'Private Key (redacted)';

  @override
  String get protRemoteHost => 'Remote Host';

  @override
  String get protUsername => 'Username';

  @override
  String get protLocalKeyPair => 'Local Key Pair';

  @override
  String get protScanRemoteHostKey => 'Scan Remote Host Key';

  @override
  String get protRemoteHostKey => 'Remote Host Key';

  @override
  String get protZfsReplicationTaskSaved => 'ZFS Replication task saved';

  @override
  String get protEditZfsReplicationTask => 'Edit ZFS Replication Task';

  @override
  String get protNewZfsReplicationTask => 'New ZFS Replication Task';

  @override
  String get protTaskName => 'Task Name';

  @override
  String get protTransport => 'Transport';

  @override
  String get protLocal => 'LOCAL';

  @override
  String get protPush => 'PUSH';

  @override
  String get protPull => 'PULL';

  @override
  String get protSourceDataset => 'Source Dataset';

  @override
  String get protBindPeriodicSnapshotTasksRecommended =>
      'Bind Periodic Snapshot Tasks (Recommended)';

  @override
  String get protSnapshotNamingSchemaAlsoInclude =>
      'Snapshot Naming Schema (also_include_naming_schema)';

  @override
  String get protPullSnapshotNamingSchemaNaming =>
      'Pull Snapshot Naming Schema (naming_schema)';

  @override
  String get protRequiredWhenNoPeriodicSnapshot =>
      'Required when no periodic snapshot task is bound';

  @override
  String get protBoundToPeriodicSnapshotTask =>
      'Bound to periodic snapshot task(s): replication runs automatically after snapshots complete.';

  @override
  String get protRecursive => 'Recursive';

  @override
  String get protRsyncTaskSaved => 'Rsync task saved';

  @override
  String get protEditRsyncTask => 'Edit Rsync Task';

  @override
  String get protNewRsyncTask => 'New Rsync Task';

  @override
  String get protMode => 'Mode';

  @override
  String get protSshAuthKeychainCredentialRecommended =>
      'SSH Auth (Keychain Credential Recommended)';

  @override
  String get protManualHostUserPrivateKey => 'Manual Host + User Private Key';

  @override
  String get protSshPort => 'SSH Port';

  @override
  String get protUser => 'User';

  @override
  String get protAutoScanRemoteHostKey =>
      'Auto-scan Remote Host Key (ssh_keyscan)';

  @override
  String get protRemotePath => 'Remote Path';

  @override
  String get protRemoteModule => 'Remote Module';

  @override
  String get protCompressTransfer => 'Compress transfer';

  @override
  String get protDeleteExtraFilesOnDestination =>
      'Delete extra files on destination';

  @override
  String get protGolden321Rule =>
      'Golden 3-2-1 rule: 3 copies, 2 media types, 1 offsite copy. Pick a folder and protection layer to prefill safe defaults.';

  @override
  String get protChooseASharedSpaceAnd =>
      'Choose a shared space and backup layer to prefill safe default schedules.';

  @override
  String get protStep1ChooseDatasetTo => 'Step 1: Choose Dataset to Protect';

  @override
  String get protStep2ChooseProtectionLayer =>
      'Step 2: Choose Protection Layer';

  @override
  String get protLocalAutoSnapshots => 'Local Auto-Snapshots';

  @override
  String get protInstantZeroOverheadRollback =>
      'Instant zero-overhead rollback';

  @override
  String get protCloudSyncS3B2Webdav => 'Cloud Sync (S3 / B2 / WebDAV)';

  @override
  String get protScheduledOffsiteCloudSync => 'Scheduled offsite cloud sync';

  @override
  String get protEncryptedDeduplicatedCloudBackup =>
      'Encrypted Deduplicated Cloud Backup';

  @override
  String get protMultiVersionEncryptedResticBackup =>
      'Multi-version encrypted Restic backup';

  @override
  String get protZfsPoolOffsiteReplication => 'ZFS Pool / Offsite Replication';

  @override
  String get protFastBlockLevelZfsReplication =>
      'Fast block-level ZFS replication';

  @override
  String get protConfigureTask => 'Configure Task';

  @override
  String get shrNativeS3ObjectBuckets => 'Native S3 Object Buckets';

  @override
  String get shrLoadingS3BucketsKeys => 'Loading S3 buckets & keys…';

  @override
  String get shrEachBucketMapsDirectlyTo =>
      'Each bucket maps directly to a ZFS dataset inheriting snapshots & quotas, or exposes existing SMB/NFS datasets read-only via DATASET layout.';

  @override
  String get shrNoNativeS3BucketsConfigured =>
      'No native S3 buckets configured.';

  @override
  String get shrDatasetRo => 'DATASET RO';

  @override
  String get shrBucketRw => 'BUCKET RW';

  @override
  String get shrOwner => 'Owner';

  @override
  String get shrDeregisterBucket => 'Deregister bucket';

  @override
  String get shrCreateS3Bucket => 'Create S3 Bucket';

  @override
  String get shrS3ServiceSettings => 'S3 Service Settings';

  @override
  String get shrS3Sigv4AccessKeys => 'S3 SigV4 Access Keys';

  @override
  String shrAccessKeySS3Sigv4(String p0) {
    return '$p0 access key(s) • S3 SigV4 only (cannot access TrueNAS API)';
  }

  @override
  String get shrNoS3AccessKeysIssued => 'No S3 access keys issued yet.';

  @override
  String get shrManageBuckets => 'Manage Buckets';

  @override
  String get shrRevokeKey => 'Revoke key';

  @override
  String get shrIssueS3AccessKey => 'Issue S3 Access Key';

  @override
  String shrDeregisteredS3BucketZfsDataset(String p0) {
    return 'Deregistered S3 bucket \"$p0\" (ZFS dataset intact)';
  }

  @override
  String shrRevokedS3AccessKey(String p0) {
    return 'Revoked S3 access key \"$p0\"';
  }

  @override
  String get shrBucketNameMustBe3 =>
      'Bucket name must be 3–63 lowercase DNS characters (a-z, 0-9, ., -), no \"..\" or IP';

  @override
  String get shrOwnerUsernameIsRequired => 'Owner username is required';

  @override
  String get shrDatasetLayoutRequiresAnExisting =>
      'DATASET layout requires an existing ZFS dataset name (e.g. tank/photos)';

  @override
  String shrSavedS3Bucket(String p0) {
    return 'Saved S3 bucket \"$p0\"';
  }

  @override
  String get shrEditS3Bucket => 'Edit S3 Bucket';

  @override
  String get shrBucketNameLowercaseDns => 'Bucket Name (lowercase DNS)';

  @override
  String get shrBucketLayout => 'Bucket Layout';

  @override
  String get shrBucketStandardReadWrite => 'BUCKET (Standard Read/Write)';

  @override
  String get shrDatasetReadOnlyOverlayOn =>
      'DATASET (Read-Only Overlay on Existing Dataset)';

  @override
  String get shrExistingZfsDatasetRequired => 'Existing ZFS Dataset (Required)';

  @override
  String get shrNewZfsDatasetPathMust =>
      'New ZFS Dataset Path (must not exist; blank = auto)';

  @override
  String get shrBucketOwnerUsername => 'Bucket Owner Username';

  @override
  String get shrEnabled => 'Enabled';

  @override
  String get shrNameAndUsernameAreRequired => 'Name and username are required';

  @override
  String shrIssuedS3Key(String p0) {
    return 'Issued S3 key \"$p0\"';
  }

  @override
  String get shrIssueS3Sigv4AccessKey => 'Issue S3 SigV4 Access Key';

  @override
  String get shrKeyName => 'Key Name';

  @override
  String get shrBoundUsername => 'Bound Username';

  @override
  String get shrAllowManagingBucketsViaS3 => 'Allow managing buckets via S3';

  @override
  String get shrSaveYourS3SecretShown => 'Save Your S3 Secret (Shown Once)';

  @override
  String get shrOnceClosedThisSecretCannot =>
      'Once closed, this Secret cannot be retrieved again and is never stored by PoolDeck.';

  @override
  String get shrCopyPair => 'Copy Pair';

  @override
  String get shrIHaveSavedIt => 'I Have Saved It';

  @override
  String get shrReactorThreadsServersMustBe =>
      'Reactor threads (servers) must be between 1 and 12';

  @override
  String get shrSavedS3ServiceSettings => 'Saved S3 service settings';

  @override
  String get shrNativeS3ServiceSettings => 'Native S3 Service Settings';

  @override
  String get shrS3Region => 'S3 Region';

  @override
  String get shrManagedRootDatasetEG => 'Managed Root Dataset (e.g. tank/s3)';

  @override
  String get shrReactorThreads112 => 'Reactor Threads (1–12)';

  @override
  String get shrNfsExports => 'NFS Exports';

  @override
  String get shrIdealForLinuxServersProxmox =>
      'Ideal for Linux servers, Proxmox hypervisors, and LAN media players.';

  @override
  String get shrNoNfsExportsConfiguredYet => 'No NFS exports configured yet.';

  @override
  String get shrAddNfsShare => 'Add NFS Share';

  @override
  String get shrBlockStorageMonitorIscsiNvme =>
      'Block Storage Monitor (iSCSI & NVMe-oF)';

  @override
  String get shrBlockStorageMonitorIscsi => 'Block Storage Monitor (iSCSI)';

  @override
  String shrActiveSessionsTargets(String p0, String p1) {
    return '$p0 active sessions • $p1 targets';
  }

  @override
  String shrActive(String p0) {
    return '$p0 active';
  }

  @override
  String shrIscsiTargetsExtentsSessions(String p0, String p1, String p2) {
    return 'iSCSI: $p0 targets / $p1 extents / $p2 sessions';
  }

  @override
  String shrNvmeOfSubsystemsNamespacesSessions(
    String p0,
    String p1,
    String p2,
  ) {
    return 'NVMe-oF: $p0 subsystems / $p1 namespaces / $p2 sessions';
  }

  @override
  String get shrMonitorLiveIscsiNvmeOf =>
      'Monitor live iSCSI & NVMe-oF sessions here. Manage service state in System Services; configure complex SAN LUN/Portal mappings in official TrueNAS WebUI.';

  @override
  String get shrManageInSystemServices => 'Manage in System Services';

  @override
  String get shrUnrestrictedAnyHost => 'Unrestricted (Any Host)';

  @override
  String get shrRo => 'RO';

  @override
  String get shrRw => 'RW';

  @override
  String get shrNfsShareDeleted => 'NFS share deleted';

  @override
  String get shrNfsShareSaved => 'NFS share saved';

  @override
  String get shrEditNfsShare => 'Edit NFS Share';

  @override
  String get shrNewNfsShare => 'New NFS Share';

  @override
  String get shrConfigureExportPathAndAllowed =>
      'Configure export path and allowed networks for Linux / hypervisor clients';

  @override
  String get shrExportPathMnt => 'Export Path (/mnt/...)';

  @override
  String get shrComment => 'Comment';

  @override
  String get shrEGProxmoxVmStore => 'e.g. Proxmox VM store';

  @override
  String get shrQuickLanSubnetPresets => 'Quick LAN Subnet Presets';

  @override
  String get shrAuthorizedNetworksCidr => 'Authorized Networks (CIDR)';

  @override
  String get shrAuthorizedHostsOptional => 'Authorized Hosts (optional)';

  @override
  String get shrReadOnlyExport => 'Read-Only Export';

  @override
  String get shrProUserGroupMapping => 'Pro: User/Group Mapping';

  @override
  String get shrOptionalMaprootMapall => 'Optional maproot / mapall';

  @override
  String get shrLoadingLiveSmbStatus => 'Loading live SMB status…';

  @override
  String shrActiveClientSOpenFile(String p0, String p1) {
    return '$p0 active client(s) · $p1 open file(s)';
  }

  @override
  String get shrActiveSmbSessionsOpenFiles =>
      'Active SMB Sessions & Open Files';

  @override
  String get shrLiveReadOnlySmbStatus =>
      'Live read-only smb.status view showing active LAN mounts and open file locks.';

  @override
  String shrConnectedClients(String p0) {
    return 'Connected Clients ($p0)';
  }

  @override
  String get shrNoActiveSmbClientSessions => 'No active SMB client sessions.';

  @override
  String get shrCipher => 'Cipher';

  @override
  String shrOpenFilesLocks(String p0) {
    return 'Open Files / Locks ($p0)';
  }

  @override
  String get shrNoOpenFileLocks => 'No open file locks.';

  @override
  String get shrDefaultShareDefaultShare => 'Default Share (DEFAULT_SHARE)';

  @override
  String get shrMacosTimeMachineTimemachineShare =>
      'macOS Time Machine (TIMEMACHINE_SHARE)';

  @override
  String get shrMultiProtocolSmbNfs => 'Multi-Protocol SMB+NFS';

  @override
  String get shrPrivateUserDatasets => 'Private User Datasets';

  @override
  String get shrLegacyShareSupportsGuestOk =>
      'Legacy Share (supports Guest OK)';

  @override
  String get shrSmbShareSettingsUpdated => 'SMB share settings updated';

  @override
  String get shrSmbShareAclSaved => 'SMB Share ACL saved';

  @override
  String shrEditSmbShare(String p0) {
    return 'Edit SMB Share \"$p0\"';
  }

  @override
  String get shrProtectedDatasetEditsHereOnly =>
      'Protected dataset: edits here only update SMB share parameters and never overwrite filesystem ACLs.';

  @override
  String get shrShareEnabled => 'Share Enabled';

  @override
  String get shrShareName => 'Share Name';

  @override
  String get shrDescriptionComment => 'Description / Comment';

  @override
  String get shrOfficialPurposePreset => 'Official Purpose Preset';

  @override
  String get shrEnableGlobalSmbAppleSmb2 =>
      'Enable global SMB Apple SMB2/3 extensions (aapl_extensions) before saving a Time Machine share.';

  @override
  String get shrAppleSmb23ExtensionsEnabled =>
      'Apple SMB2/3 extensions enabled.';

  @override
  String get shrEnable => 'Enable';

  @override
  String get shrAllowGuestAccessGuestok => 'Allow Guest Access (guestok)';

  @override
  String get shrDisableToPreventUnauthenticatedLan =>
      'Disable to prevent unauthenticated LAN access (recommended)';

  @override
  String get shrGuestOkIsAvailableUnder =>
      'Guest OK is available under the LEGACY_SHARE preset only';

  @override
  String get shrAccessBasedShareEnumerationAbe =>
      'Access-Based Share Enumeration (ABE)';

  @override
  String get shrBrowsableToNetworkClients => 'Browsable to Network Clients';

  @override
  String get shrProSmbShareAcl => 'Pro: SMB Share ACL';

  @override
  String shrEntriesSeparateFromZfsFilesystem(String p0) {
    return '$p0 entries (separate from ZFS filesystem ACL)';
  }

  @override
  String get shrSaveShareAcl => 'Save Share ACL';

  @override
  String get shrReviewSave => 'Review & Save';

  @override
  String get shrLoadingWebshareConfiguration =>
      'Loading WebShare configuration…';

  @override
  String get shrWebshareBrowserShares => 'WebShare Browser Shares';

  @override
  String get shrBrowserNativeFileSharingBacked =>
      'Browser-native file sharing backed by TrueSearch indexing and optional AI MCP server access.';

  @override
  String shrTruesearchReadyIndexed(String p0) {
    return 'TrueSearch Ready ($p0 indexed)';
  }

  @override
  String get shrTruesearchStopped => 'TrueSearch Stopped';

  @override
  String shrPasskey(String p0) {
    return 'Passkey: $p0';
  }

  @override
  String get shrAiMcpCreate => 'AI MCP (Create)';

  @override
  String get shrAiMcpReadOnly => 'AI MCP (Read-Only)';

  @override
  String get shrNoWebshareEntriesConfiguredYet =>
      'No WebShare entries configured yet.';

  @override
  String get shrHomeBase => 'Home Base';

  @override
  String get shrAddWebshare => 'Add WebShare';

  @override
  String get shrSearchPasskeyMcp => 'Search / Passkey / MCP';

  @override
  String get shrOpenWebui => 'Open WebUI';

  @override
  String shrDeletedWebshare(String p0) {
    return 'Deleted WebShare \"$p0\"';
  }

  @override
  String get shrNameIsRequired => 'Name is required';

  @override
  String get shrPathMustStartWithMnt => 'Path must start with /mnt/ without ..';

  @override
  String shrSavedWebshare(String p0) {
    return 'Saved WebShare \"$p0\"';
  }

  @override
  String get shrEditWebshare => 'Edit WebShare';

  @override
  String get shrNewWebshare => 'New WebShare';

  @override
  String get shrZfsPathMnt => 'ZFS Path (/mnt/...)';

  @override
  String get shrUserHomeBase => 'User Home Base';

  @override
  String get shrAtMostOneWebshareMay =>
      'At most one WebShare may act as the user home base path';

  @override
  String get shrSavedGlobalWebshareSettings => 'Saved global WebShare settings';

  @override
  String get shrWebshareAiMcpSettings => 'WebShare & AI MCP Settings';

  @override
  String get shrEnableTruesearchIndexing => 'Enable TrueSearch Indexing';

  @override
  String get shrBuildsLocalSpotlightCompatibleIndex =>
      'Builds local Spotlight-compatible index across WebShare folders';

  @override
  String get shrPasskeyPolicy => 'Passkey Policy';

  @override
  String get shrEnabledOptional => 'ENABLED (Optional)';

  @override
  String get shrRequired => 'REQUIRED';

  @override
  String get shrDisabled => 'DISABLED';

  @override
  String get shrEnableWebshareAiMcpServer => 'Enable WebShare AI MCP Server';

  @override
  String get shrLetsAuthorizedUsersConnectAn =>
      'Lets authorized users connect an AI assistant to their WebShare files via MCP';

  @override
  String get shrAllowAiAssistantToCreate =>
      'Allow AI Assistant to Create New Files (Read-Only by Default)';

  @override
  String get shrEvenWhenEnabledTruenasStrictly =>
      'Even when enabled, TrueNAS strictly forbids overwriting, renaming, or deleting existing files';

  @override
  String stgPoolImportedOnline(String p0) {
    return 'Pool \"$p0\" imported online';
  }

  @override
  String get stgImportExistingZfsPool => 'Import Existing ZFS Pool';

  @override
  String get stgScanAndImportUnmountedZfs =>
      'Scan and import unmounted ZFS pools without erasing data';

  @override
  String get stgScansAttachedDrivesForExported =>
      'Scans attached drives for exported/existing ZFS pools and imports them without erasing data.';

  @override
  String get stgNoUnimportedZfsPoolsDetected =>
      'No unimported ZFS pools detected on attached drives.';

  @override
  String get stgImport => 'Import';

  @override
  String get stgRescan => 'Rescan';

  @override
  String stgAttachedToPoolMirror(String p0, String p1) {
    return 'Attached $p0 to pool \"$p1\" mirror';
  }

  @override
  String stgAttachMirrorDisk(String p0) {
    return 'Attach Mirror Disk ($p0)';
  }

  @override
  String get stgThisPoolUsesRaidzVdevs =>
      'This pool uses RAIDZ vdevs; pool.attach only applies to single-disk Stripe or Mirror vdevs.';

  @override
  String get stgTargetDataVdev => 'Target Data Vdev';

  @override
  String stgNoUnusedDiskWithCapacity(String p0) {
    return 'No unused disk with capacity >= $p0 available.';
  }

  @override
  String get stgUnusedDiskCapacityVerified => 'Unused Disk (Capacity Verified)';

  @override
  String get stgWarningAllExistingDataOn =>
      'Warning: all existing data on the selected disk will be permanently wiped during mirror attach.';

  @override
  String get stgReviewAttach => 'Review & Attach';

  @override
  String stgZfsFeatureFlagsUpgradedOn(String p0) {
    return 'ZFS feature flags upgraded on \"$p0\"';
  }

  @override
  String stgUpgradeZfsFeatureFlags(String p0) {
    return 'Upgrade ZFS Feature Flags ($p0)';
  }

  @override
  String get stgIrreversibleOneWayUpgradeOnce =>
      'IRREVERSIBLE ONE-WAY UPGRADE: Once upgraded, older TrueNAS or OpenZFS versions will NOT be able to import this pool.';

  @override
  String get stgIUnderstandThisUpgradeIs =>
      'I understand this upgrade is permanent and one-way';

  @override
  String get stgReviewUpgrade => 'Review & Upgrade';

  @override
  String stgPoolDestroyed(String p0) {
    return 'Pool \"$p0\" destroyed';
  }

  @override
  String stgPoolExportedSafely(String p0) {
    return 'Pool \"$p0\" exported safely';
  }

  @override
  String get stgDefaultSafeModeDestroyFalse =>
      'Default safe mode (destroy=false) unmounts the pool cleanly while keeping all data on disk. Pool name confirmation is required in the next step.';

  @override
  String get stgDeleteShareConfigsOnThis =>
      'Delete share configs on this pool (cascade)';

  @override
  String get stgRestartServicesUsingThisPool =>
      'Restart services using this pool';

  @override
  String get stgDestroyAllDataOnDrives =>
      'Destroy all data on drives (destroy=true)';

  @override
  String get stgDangerKeepOffUnlessWiping =>
      'DANGER: Keep OFF unless wiping drives permanently.';

  @override
  String get stgNextConfirmPoolName => 'Next: Confirm Pool Name';

  @override
  String get stgPoolLifecycleOperations => 'Pool Lifecycle Operations';

  @override
  String get stgExpandAttachMirrorZfsUpgrade =>
      'Expand • Attach Mirror • ZFS Upgrade • Safe Export';

  @override
  String get stgZfsUpgrade => 'ZFS Upgrade';

  @override
  String get stgNewOpenzfsFeatureFlagsAre =>
      'New OpenZFS feature flags are available for this pool (optional, one-way upgrade).';

  @override
  String stgPoolExpanded(String p0) {
    return 'Pool \"$p0\" expanded';
  }

  @override
  String get stgExpandPool => 'Expand Pool';

  @override
  String get stgAttachMirror => 'Attach Mirror';

  @override
  String get stgUpgradeZfs => 'Upgrade ZFS';

  @override
  String get stgExportPool => 'Export Pool';

  @override
  String get stgScrutinyConfiguredButUnreachableUsing =>
      'Scrutiny configured but unreachable (using native telemetry)';

  @override
  String get stgNoScrutinyInstanceDetectedLink =>
      'No Scrutiny instance detected. Link a custom/LAN Scrutiny URL to view POH, 05/C5/C6 & NVMe wear.';

  @override
  String get stgLinkUrl => 'Link URL';

  @override
  String get stgPassed => 'Passed';

  @override
  String get stgSmartFailed => 'SMART Failed';

  @override
  String get stgScrutinyWarn => 'Scrutiny Warn';

  @override
  String get stgCritical => 'Critical';

  @override
  String stgScrutinyDeepSmart(String p0) {
    return 'Scrutiny Deep SMART ($p0)';
  }

  @override
  String get stgPowerOn => 'Power-On';

  @override
  String get stgPowerCycles => 'Power Cycles';

  @override
  String get stgFirmware => 'Firmware';

  @override
  String get stgTotalWritten => 'Total Written';

  @override
  String get stgLoadingDetailedSmartAttributes =>
      'Loading detailed SMART attributes…';

  @override
  String stgNvmeRemainingEnduranceUsed(String p0, String p1) {
    return 'NVMe Remaining Endurance: $p0% ($p1% used)';
  }

  @override
  String get stgAvailableSpare => 'Available Spare';

  @override
  String get stgMediaErrors => 'Media Errors';

  @override
  String get stgCriticalWarn => 'Critical Warn';

  @override
  String get stg05Reallocated => '05 Reallocated';

  @override
  String get stgC5Pending => 'C5 Pending';

  @override
  String get stgC6Uncorrectable => 'C6 Uncorrectable';

  @override
  String get stgBbReportedUnc => 'BB Reported Unc.';

  @override
  String get stgBcCmdTimeout => 'BC Cmd Timeout';

  @override
  String stgFlaggedScrutinyAttributes(String p0) {
    return 'Flagged Scrutiny Attributes ($p0)';
  }

  @override
  String get stgSourceAutoDetectedScrutinyRead =>
      'Source: Auto-detected Scrutiny read-only API';

  @override
  String stgSourceCustomScrutiny(String p0) {
    return 'Source: Custom Scrutiny ($p0)';
  }

  @override
  String get stgConfigure => 'Configure';

  @override
  String get stgConfigureScrutinyReadOnlyEndpoint =>
      'Configure Scrutiny Read-Only Endpoint';

  @override
  String get stgPooldeckAutoDiscoversScrutinyInstalled =>
      'PoolDeck auto-discovers Scrutiny installed on this TrueNAS. Enter a custom LAN or HTTPS URL below (leave blank to auto-discover):';

  @override
  String get stgScrutinyBaseUrl => 'Scrutiny Base URL';

  @override
  String get stgSecurityReadOnlyGetOnly =>
      'Security: Read-only GET only; HTTPS enforces TOFU pinning; plaintext HTTP restricted to LAN/Tailscale hosts.';

  @override
  String get stgTestSave => 'Test & Save';

  @override
  String stgTriggeredNow(String p0) {
    return 'Triggered \"$p0\" now';
  }

  @override
  String stgDeletedSMAR(String p0) {
    return 'Deleted S.M.A.R.T. schedule \"$p0\"';
  }

  @override
  String get stgNoSchedulesYetShortLong =>
      'No schedules yet · Short / Long / Conveyance via official Cron + smartctl';

  @override
  String stgSMART(String p0) {
    return '$p0 S.M.A.R.T. schedule(s) · Serial-pinned, NVMe-safe';
  }

  @override
  String get stgScheduledSMAR => 'Scheduled S.M.A.R.T. Disk Self-Tests';

  @override
  String get stgNone => 'None';

  @override
  String stgActive(String p0) {
    return '$p0 active';
  }

  @override
  String get stgSchedulesShortLongAndConveyance =>
      'Schedules Short, Long, and Conveyance smartctl self-tests pinned by drive serial via official TrueNAS Cron Jobs.';

  @override
  String get stgLockedApiDrift => 'Locked (API Drift)';

  @override
  String get stgAddSMAR => 'Add S.M.A.R.T. Test';

  @override
  String get stgInstallScrutinyForHistory => 'Install Scrutiny for History';

  @override
  String stgScrutinyLinked(String p0) {
    return 'Scrutiny Linked ($p0)';
  }

  @override
  String get stgLinkScrutinyUrl => 'Link Scrutiny URL';

  @override
  String get stgNoticeBreakingCronjobSchemaDrift =>
      'Notice: Breaking cronjob.* schema drift detected on this TrueNAS version; write buttons are automatically locked.';

  @override
  String get stgRecommendedScheduleAWeeklyShort =>
      'Recommended: schedule a weekly Short test and a monthly Long test (offset from ZFS Scrub), plus Conveyance for newly shipped HDDs.';

  @override
  String get stgSystemCronTask => 'System Cron Task';

  @override
  String get stgRunNow => 'Run Now';

  @override
  String get stgPleaseSelectAtLeast1 =>
      'Please select at least 1 target drive.';

  @override
  String stgSavedSMAR(String p0) {
    return 'Saved S.M.A.R.T. schedule ($p0)';
  }

  @override
  String get stgScheduleSMAR => 'Schedule S.M.A.R.T. Disk Test';

  @override
  String get stgEditSMAR => 'Edit S.M.A.R.T. Disk Test';

  @override
  String get stgPoweredByOfficialTruenasCron =>
      'Powered by official TrueNAS Cron Jobs + smartctl with serial pinning';

  @override
  String get stgSelfTestMode => 'Self-Test Mode';

  @override
  String get stgTargetDrives => 'Target Drives';

  @override
  String get stgNoPhysicalDisksAvailable => 'No physical disks available.';

  @override
  String get stgNvmeDoesNotSupportConveyance =>
      'NVMe does not support Conveyance (auto-skipped)';

  @override
  String get stgCustomLabelOptional => 'Custom Label (optional)';

  @override
  String get stgEGWeeklyDataPool => 'e.g. Weekly data pool check';

  @override
  String get stgWeeklySun0200 => 'Weekly Sun 02:00';

  @override
  String get stgMonthly15th0300 => 'Monthly 15th 03:00';

  @override
  String get stgEnabled => 'Enabled';

  @override
  String get stgHideStdoutAvoidMailNoise => 'Hide stdout (avoid mail noise)';

  @override
  String get stgTransparentCommandPreview => 'Transparent Command Preview';

  @override
  String get stgPreviewSaveSchedule => 'Preview & Save Schedule';

  @override
  String get stgEncryptedLocked => 'Encrypted (Locked)';

  @override
  String get stgEncrypted => 'Encrypted';

  @override
  String stgShareS(String p0) {
    return '$p0 share(s)';
  }

  @override
  String stgChildRen(String p0) {
    return '$p0 child(ren)';
  }

  @override
  String get stgUnlockDataset => 'Unlock Dataset';

  @override
  String get stgLockDataset => 'Lock Dataset';

  @override
  String get stgBrowse => 'Browse';

  @override
  String get stgSnapshots => 'Snapshots';

  @override
  String get stgProperties => 'Properties';

  @override
  String stgZfsDatasets(String p0) {
    return 'ZFS Datasets ($p0)';
  }

  @override
  String get stgManageQuotasCompressionEncryptedUnlock =>
      'Manage quotas, compression, encrypted unlock/lock, and nested ZFS datasets';

  @override
  String get stgNewSpaceDataset => 'New Space / Dataset';

  @override
  String get stgNoUserDatasetsFoundOn =>
      'No user datasets found on active pools.';

  @override
  String get stgIxAppsSystemReadOnly =>
      'ix-apps / .system (read-only protected)';

  @override
  String get stgNoZvolBlockVolumesPresent =>
      'No ZVOL block volumes present (typically created for VM disks or iSCSI extents).';

  @override
  String virtStartedLxcContainer(String p0) {
    return 'Started LXC container \"$p0\"';
  }

  @override
  String virtStoppedLxcContainer(String p0) {
    return 'Stopped LXC container \"$p0\"';
  }

  @override
  String get virtSafeDefaultKeepsRecursiveFalse =>
      'Safe default keeps recursive=false: deletion is refused if child datasets or snapshots exist.';

  @override
  String get virtForceStopIfStillRunning =>
      'Force stop if still running (force)';

  @override
  String get virtAlsoPermanentlyDestroyChildDatasets =>
      'Also permanently destroy child datasets, snapshots & clones (recursive)';

  @override
  String get virtContinue => 'Continue';

  @override
  String virtDeletedLxcContainer(String p0) {
    return 'Deleted LXC container \"$p0\"';
  }

  @override
  String get virtLxcSystemContainers => 'LXC System Containers';

  @override
  String get virtGlobalLxcSettings => 'Global LXC Settings';

  @override
  String get virtDeployImageInWebui => 'Deploy Image in WebUI';

  @override
  String get virtNoLxcSystemContainersOn =>
      'No LXC system containers on this TrueNAS host yet.';

  @override
  String get virtUnlimitedRam => 'Unlimited RAM';

  @override
  String get virtForceKill => 'Force Kill';

  @override
  String get virtEdit => 'Edit';

  @override
  String get virtMemoryCapMustBeAn =>
      'Memory cap must be an integer >= 20 MiB (or blank for unlimited)';

  @override
  String get virtShutdownTimeoutMustBeBetween =>
      'Shutdown timeout must be between 5 and 300 seconds';

  @override
  String virtUpdatedContainer(String p0) {
    return 'Updated container \"$p0\"';
  }

  @override
  String virtEditLxcContainer(String p0) {
    return 'Edit LXC Container · $p0';
  }

  @override
  String get virtDescription => 'Description';

  @override
  String get virtMemoryLimitMibBlankUnlimited =>
      'Memory Limit (MiB, blank = unlimited)';

  @override
  String get virtCpuSetOptionalEG => 'CPU Set (optional, e.g. 0-3)';

  @override
  String get virtShutdownTimeout5300s => 'Shutdown Timeout (5–300s)';

  @override
  String get virtAutostartOnBoot => 'Autostart on Boot';

  @override
  String get virtUpdatedGlobalLxcSettings => 'Updated global LXC settings';

  @override
  String get virtPreferredPool => 'Preferred Pool';

  @override
  String get virtUnset => 'Unset';

  @override
  String get virtDefaultBridge => 'Default Bridge';

  @override
  String get virtAutoUnset => 'Auto / Unset';

  @override
  String get virtIpv4BridgeCidr => 'IPv4 Bridge CIDR';

  @override
  String get virtIpv6BridgeCidr => 'IPv6 Bridge CIDR';

  @override
  String virtSentCommandTo(String p0, String p1) {
    return 'Sent \"$p0\" command to \"$p1\"';
  }

  @override
  String virtWebConsoleUnavailableFor(String p0, String p1) {
    return 'Web console unavailable for \"$p0\": $p1';
  }

  @override
  String virtNoLiveNovncWebConsole(String p0) {
    return 'No live noVNC web console URL available for \"$p0\".';
  }

  @override
  String virtOpenedNovncConsoleFor(String p0) {
    return 'Opened noVNC console for \"$p0\"';
  }

  @override
  String virtCouldNotOpenBrowserAutomatically(String p0) {
    return 'Could not open browser automatically: $p0';
  }

  @override
  String get virtCopyUrl => 'Copy URL';

  @override
  String virtClonedVmAs(String p0) {
    return 'Cloned VM as \"$p0\"';
  }

  @override
  String get virtAlsoPermanentlyDestroyAttachedZvol =>
      'Also permanently destroy attached ZVOL disks (kept safe by default)';

  @override
  String virtDeletedVm(String p0) {
    return 'Deleted VM \"$p0\"';
  }

  @override
  String get virtKvmReady => 'KVM Ready';

  @override
  String get virtKvmUnavailable => 'KVM Unavailable';

  @override
  String virtFreeRamGib(String p0) {
    return 'Free RAM $p0 GiB';
  }

  @override
  String virtRunning(String p0, String p1) {
    return 'Running $p0 / $p1';
  }

  @override
  String get virtNewVm => 'New VM';

  @override
  String get virtNoKvmVirtualMachinesYet => 'No KVM virtual machines yet';

  @override
  String get virtDeployHomeAssistantUbuntuWindows =>
      'Deploy Home Assistant, Ubuntu, Windows 11, or OpenWrt with guided presets and noVNC console.';

  @override
  String get virtIncusInstancesReadOnly => 'Incus Instances (Read-Only)';

  @override
  String virtExperimentalInstanceSStrictlyRead(String p0) {
    return '$p0 experimental instance(s) · strictly read-only';
  }

  @override
  String get virtReadOnly => 'Read-Only';

  @override
  String get virtIncusInstancesOnThisTruenas =>
      'Incus instances on this TrueNAS host are experimental and shown in read-only mode.';

  @override
  String get virtNoIncusInstancesDetectedOn =>
      'No Incus instances detected on this NAS.';

  @override
  String get virtStopped => 'Stopped';

  @override
  String get virtError => 'Error';

  @override
  String get virtAutostart => ' · Autostart';

  @override
  String get virtWebConsoleNovnc => 'Web Console (noVNC)';

  @override
  String get virtShutdown => 'Shutdown';

  @override
  String get virtStart => 'Start';

  @override
  String get virtPowerOff => 'Power Off';

  @override
  String virtDevices(String p0) {
    return 'Devices ($p0)';
  }

  @override
  String get virtAttachedVirtualHardware => 'Attached Virtual Hardware';

  @override
  String get virtNewVmName => 'New VM Name';

  @override
  String virtMacGenerationFailed(String p0) {
    return 'MAC generation failed: $p0';
  }

  @override
  String virtVmCreatedWithDeviceS(String p0, String p1) {
    return 'VM \"$p0\" created with $p1 device(s)';
  }

  @override
  String get virtCreateKvmVirtualMachine => 'Create KVM Virtual Machine';

  @override
  String get virtStartFromAPlainLanguage =>
      'Start from a plain-language preset or fine-tune virtual hardware';

  @override
  String get virtQuickOsPresets => 'Quick OS Presets';

  @override
  String get virtVmName => 'VM Name';

  @override
  String get virtPleaseEnterAVmName => 'Please enter a VM name';

  @override
  String get virtLettersDigitsHyphensAndUnderscores =>
      'Letters, digits, hyphens, and underscores only';

  @override
  String get virtDescriptionOptional => 'Description (optional)';

  @override
  String get virtVcpus => 'vCPUs';

  @override
  String get virtMin1 => 'Min 1';

  @override
  String get virtCores => 'Cores';

  @override
  String virtMax(String p0) {
    return 'Max $p0';
  }

  @override
  String get virtThreads => 'Threads';

  @override
  String get virtMemoryMib => 'Memory (MiB)';

  @override
  String virtHostAvailableRamGibMib(String p0, String p1) {
    return 'Host available RAM: ~$p0 GiB ($p1 MiB)';
  }

  @override
  String get virtMinimum256Mib => 'Minimum 256 MiB';

  @override
  String virtExceedsHostAvailableRamMib(String p0) {
    return 'Exceeds host available RAM ($p0 MiB)';
  }

  @override
  String get virtBootloader => 'Bootloader';

  @override
  String get virtStartAutomaticallyOnNasBoot =>
      'Start automatically on NAS boot';

  @override
  String get virtInitialVirtualHardware => 'Initial Virtual Hardware';

  @override
  String get virtAttachExistingZvolDiskOptional =>
      'Attach existing ZVOL disk (optional)';

  @override
  String get virtNoneForNowAttachLater => 'None for now (attach later)';

  @override
  String get virtInstallationIsoPathOptional =>
      'Installation ISO path (optional)';

  @override
  String get virtAttachVirtioNetworkAdapter => 'Attach VirtIO Network Adapter';

  @override
  String get virtAttachToHostNicBridge => 'Attach to host NIC / Bridge';

  @override
  String get virtRecommendedAttachToBr0Bridge =>
      'Recommended: attach to br0 bridge for VM-to-host communication';

  @override
  String get virtMacAddressAutoIfEmpty => 'MAC Address (auto if empty)';

  @override
  String get virtRandom => 'Random';

  @override
  String get virtAttachNovncWebDisplayDevice =>
      'Attach noVNC Web Display Device';

  @override
  String get virtAllowsOpeningTheLiveWeb =>
      'Allows opening the live web console directly from PoolDeck';

  @override
  String get virtPreviewCreateVm => 'Preview & Create VM';

  @override
  String virtVmUpdated(String p0) {
    return 'VM \"$p0\" updated';
  }

  @override
  String get virtEditVirtualMachine => 'Edit Virtual Machine';

  @override
  String get virtVmDeviceSaved => 'VM device saved';

  @override
  String virtDetached(String p0) {
    return 'Detached $p0';
  }

  @override
  String get virtVmHardwareDevices => 'VM Hardware Devices';

  @override
  String get virtNoVirtualDevicesAttachedYet =>
      'No virtual devices attached yet.';

  @override
  String get virtRemoveDevice => 'Remove device';

  @override
  String get virtAttachNewDevice => 'Attach New Device';

  @override
  String get virtAttachDevice => 'Attach Device';

  @override
  String virtEditDevice(String p0) {
    return 'Edit Device #$p0';
  }

  @override
  String get virtDeviceType => 'Device Type';

  @override
  String get virtSelectZvolDisk => 'Select ZVOL Disk';

  @override
  String get virtDiskPath => 'Disk Path';

  @override
  String get virtIsoImagePath => 'ISO Image Path';

  @override
  String get virtHostNicBridge => 'Host NIC / Bridge';

  @override
  String get virtMacAddress => 'MAC Address';

  @override
  String get virtEnableNovncWeb => 'Enable noVNC Web';

  @override
  String get virtPreviewSaveDevice => 'Preview & Save Device';

  @override
  String get langOptionChinese => '中文';

  @override
  String uptimeDaysHours(String p0, String p1) {
    return '${p0}d ${p1}h';
  }

  @override
  String uptimeHoursMinutes(String p0, String p1) {
    return '${p0}h ${p1}m';
  }

  @override
  String uptimeMinutesOnly(String p0) {
    return '${p0}m';
  }

  @override
  String get refreshBadge5s => '5s Auto';

  @override
  String get refreshBadge15s => '15s Auto';

  @override
  String get refreshBadge30s => '30s Auto';

  @override
  String get refreshBadge60s => '60s Auto';

  @override
  String get refreshBadgeManual => 'Manual';

  @override
  String get refreshTitle5s => 'Real-Time (5s pulse / 30s full)';

  @override
  String get refreshTitle15s => 'Balanced (15s pulse / 60s full, Recommended)';

  @override
  String get refreshTitle30s => 'Eco (30s pulse / 2m full)';

  @override
  String get refreshTitle60s => 'Low Power (60s pulse / 5m full)';

  @override
  String get refreshTitleManual => 'Manual Only (Live alert push stays on)';

  @override
  String get catLabelMedia => 'Media';

  @override
  String get catLabelPhotos => 'Photos';

  @override
  String get catLabelPhotography => 'Photography';

  @override
  String get catLabelStorage => 'Storage';

  @override
  String get catLabelDownloads => 'Downloads';

  @override
  String get catLabelNetworking => 'Networking';

  @override
  String get catLabelNetwork => 'Network';

  @override
  String get catLabelSecurity => 'Security';

  @override
  String get catLabelAuth => 'Authentication';

  @override
  String get catLabelHomeAuto => 'Home Automation';

  @override
  String get catLabelHome => 'Home';

  @override
  String get catLabelProductivity => 'Productivity';

  @override
  String get catLabelAi => 'AI & ML';

  @override
  String get catLabelDatabases => 'Databases';

  @override
  String get catLabelDatabase => 'Database';

  @override
  String get catLabelMonitoring => 'Monitoring';

  @override
  String get catLabelCameras => 'Cameras';

  @override
  String get catLabelFinancial => 'Financial';

  @override
  String get catLabelFinance => 'Finance';

  @override
  String get catLabelDeveloper => 'Developer';

  @override
  String get catLabelDevelopment => 'Development';

  @override
  String get catLabelGames => 'Games';

  @override
  String get catLabelGaming => 'Gaming';

  @override
  String get catLabelBooks => 'Books';

  @override
  String get catLabelMusic => 'Music';

  @override
  String get catLabelCommunication => 'Communication';

  @override
  String get catLabelTools => 'Tools';

  @override
  String get catLabelUtilities => 'Utilities';

  @override
  String get catLabelWeb => 'Web';

  @override
  String get catLabelCloud => 'Cloud';

  @override
  String get catLabelAnalytics => 'Analytics';

  @override
  String get catLabelEducation => 'Education';

  @override
  String get catLabelCustom => 'Custom';

  @override
  String get catLabelFitness => 'Fitness';

  @override
  String get catLabelHealth => 'Health';

  @override
  String get catLabelManagement => 'Management';

  @override
  String get catLabelSocial => 'Social';

  @override
  String get catLabelOthers => 'Others';

  @override
  String get catLabelFallback => 'Utilities';

  @override
  String get signpostNotificationsPro =>
      'Need raw SMTP tuning, Telegram/Slack/Webhook channels, or per-class alert muting?';

  @override
  String get signpostSecurityPro =>
      'Need ACME DNS-01, Static IP/Bridge, NTP, API Keys, or Boot Environments?';

  @override
  String get signpostProtectionPro =>
      'Need Restic deduplicated vaults, ZFS Replication, Rsync, or SSH Keychain?';

  @override
  String get signpostStoragePro =>
      'Need ZFS datasets/ZVOLs or custom S.M.A.R.T. self-test schedules?';

  @override
  String get signpostSpacesPro =>
      'Need ZFS dataset tree, encrypted unlock, NFS/iSCSI block targets, or Linux group GIDs?';

  @override
  String get signpostMobileOpsPro =>
      'Need System Services, Cron/Boot Envs, API Keys, or API Diagnostics?';

  @override
  String get signpostAppsPro =>
      'Need KVM Virtual Machines, custom Docker Compose import, or 3rd-party community stores?';

  @override
  String get svcTitleSmb => 'SMB File Sharing';

  @override
  String get svcDescSmb => 'Windows / macOS / mobile LAN file sharing';

  @override
  String get svcTitleSsh => 'SSH Terminal';

  @override
  String get svcDescSsh =>
      'Shell administration & SFTP (recommend disabling password auth)';

  @override
  String get svcTitleUps => 'UPS Power Guard';

  @override
  String get svcDescUps =>
      'Graceful auto-shutdown on battery to protect ZFS pools';

  @override
  String get svcTitleNfs => 'NFS Network Shares';

  @override
  String get svcDescNfs =>
      'High-speed mounts for Linux, Proxmox, K8s & media players';

  @override
  String get svcTitleFtp => 'FTP File Transfer';

  @override
  String get svcDescFtp =>
      'Legacy FTP / FTPS transfer daemon (enable on LAN as needed)';

  @override
  String get svcTitleIscsi => 'iSCSI Block Target';

  @override
  String get svcDescIscsi => 'SAN block-level storage sharing';

  @override
  String get svcTitleNvmeof => 'NVMe-oF Block Storage';

  @override
  String get svcDescNvmeof => 'High-speed NVMe over Fabrics block storage';

  @override
  String get svcDescGeneric => 'TrueNAS system daemon';

  @override
  String svcSshConfigBrief(String p0, String p1, String p2) {
    return 'Port $p0 · Password Auth: $p1 · Root: $p2';
  }

  @override
  String svcToggleStarted(String p0) {
    return 'Service \"$p0\" started.';
  }

  @override
  String svcToggleStopped(String p0) {
    return 'Service \"$p0\" stopped.';
  }

  @override
  String svcAutostartOn(String p0) {
    return 'Autostart enabled for \"$p0\".';
  }

  @override
  String svcAutostartOff(String p0) {
    return 'Autostart disabled for \"$p0\".';
  }

  @override
  String get sysNavGroupAlerts => 'Alerts & UPS';

  @override
  String get sysNavGroupSecurity => 'Security & Audit';

  @override
  String get sysNavGroupNetwork => 'Network & Services';

  @override
  String get sysNavGroupAutomation => 'System & Automation';

  @override
  String get sysTabTitleServices => 'System Services';

  @override
  String get sysTabTitleAutomation => 'Automation & Boot Envs';

  @override
  String get sysTabTitleGeneral => 'General, Keys & Compat';

  @override
  String get sysTabTitleDefault => 'System Management';

  @override
  String get vmPresetHintHaos =>
      'Recommended for Home Assistant OS: 2 vCPU / 4 GiB / UEFI / noVNC';

  @override
  String get vmPresetHintUbuntu =>
      'General Linux server: 2 vCPU / 4 GiB / UEFI / VirtIO';

  @override
  String get vmPresetHintWindows =>
      'Desktop / office VM: 4 vCPU / 8 GiB / UEFI / noVNC';

  @override
  String get vmPresetTitleOpenwrt => 'OpenWrt Router';

  @override
  String get vmPresetHintOpenwrt =>
      'Lightweight side-router: 2 vCPU / 1 GiB / UEFI / VirtIO NIC';

  @override
  String get auditGroupStorage => 'Storage & Hardware Health';

  @override
  String get auditGroupProtection => 'Data Protection & DR';

  @override
  String get auditGroupSecurity => 'Accounts & Network Security';

  @override
  String get auditGroupRuntime => 'Apps & Virtualization Runtime';

  @override
  String auditSummaryOkOnly(String p0, String p1) {
    return '$p0/$p1 passed';
  }

  @override
  String auditSummaryOkWarn(String p0, String p1, String p2) {
    return '$p0/$p1 passed • $p2 need review';
  }

  @override
  String get auditSecPools => 'POOLS';

  @override
  String get auditSecSpaces => 'SPACES';

  @override
  String get auditSecUsers => 'USERS';

  @override
  String get auditSecSnapshots => 'SNAPSHOTS';

  @override
  String get auditSecApps => 'APPS';

  @override
  String get auditSecServices => 'SERVICES';

  @override
  String get auditSecSecurity => 'SECURITY';

  @override
  String get auditSecVms => 'VMS';

  @override
  String get auditSecNetwork => 'NETWORK';

  @override
  String get auditSecCron => 'CRON';

  @override
  String get auditSecScripts => 'SCRIPTS';

  @override
  String get auditSecNfs => 'NFS';

  @override
  String get auditSecSystem => 'SYSTEM';

  @override
  String get spacePresetPhotos => 'Family Photos';

  @override
  String get spacePresetMedia => 'Media Library';

  @override
  String get spacePresetDocs => 'Documents';

  @override
  String get spacePresetBackup => 'Device Backups';

  @override
  String get spaceQuickCreateCollapse => 'Hide quick create';

  @override
  String get spaceQuickCreateExpand => 'Create first family member';

  @override
  String get spaceQuickUserHint => 'Username (e.g. alex)';

  @override
  String get spaceQuickNickHint => 'Display Name (optional)';

  @override
  String get spaceQuickPwdHint => 'Password (min 4 chars)';

  @override
  String apiCompatRbacHiddenReason(String p0) {
    return 'Hidden by current read-only/restricted account permissions (not a $p0 API incompatibility)';
  }

  @override
  String cronJobEnabledToast(String p0) {
    return 'Cron job \"$p0\" enabled';
  }

  @override
  String cronJobPausedToast(String p0) {
    return 'Cron job \"$p0\" paused';
  }

  @override
  String poolAutoTrimOnToast(String p0) {
    return 'Set Auto-TRIM on \"$p0\" to ON.';
  }

  @override
  String poolAutoTrimOffToast(String p0) {
    return 'Set Auto-TRIM on \"$p0\" to OFF.';
  }

  @override
  String sec2faUserBound(String p0) {
    return 'Current Admin ($p0): TOTP Bound';
  }

  @override
  String sec2faUserUnbound(String p0) {
    return 'Current Admin ($p0): Not Bound';
  }

  @override
  String secTimezoneChip(String p0) {
    return 'Timezone: $p0';
  }

  @override
  String get secTimezoneAuto => 'Auto';

  @override
  String genTimezoneHttpsSummary(String p0, String p1) {
    return 'Timezone: $p0 • Force HTTPS: $p1';
  }

  @override
  String tlsCertSummaryActive(String p0, String p1, String p2) {
    return 'Active WebUI cert: $p0$p1 · $p2 total';
  }

  @override
  String tlsCertExpiredSuffix(String p0) {
    return ' (expired ${p0}d ago)';
  }

  @override
  String tlsCertDaysLeftSuffix(String p0) {
    return ' (${p0}d left)';
  }

  @override
  String get scrutinyUrlHint =>
      'http://192.168.1.50:30080 or https://scrutiny.home.arpa';

  @override
  String protLifetimeKeep(String p0, String p1) {
    return 'Keep $p0 $p1';
  }

  @override
  String get protUnitHour => 'hour(s)';

  @override
  String get protUnitDay => 'day(s)';

  @override
  String get protUnitWeek => 'week(s)';

  @override
  String get protUnitMonth => 'month(s)';

  @override
  String get protUnitYear => 'year(s)';

  @override
  String protSnapTaskEnabled(String p0) {
    return 'Snapshot task \"$p0\" enabled';
  }

  @override
  String protSnapTaskPaused(String p0) {
    return 'Snapshot task \"$p0\" paused';
  }

  @override
  String protSnapTaskMeta(String p0, String p1) {
    return 'Recursive: $p0 • Naming: $p1';
  }

  @override
  String protCloudSyncEnabled(String p0) {
    return 'Cloud Sync \"$p0\" enabled';
  }

  @override
  String protCloudSyncPaused(String p0) {
    return 'Cloud Sync \"$p0\" paused';
  }

  @override
  String get protWebdavOtherLabel => 'Other / Alist / WebDAV';

  @override
  String get protResticPwdRequired =>
      'Repository Password (required, redacted)';

  @override
  String get protResticPwdReset =>
      'Reset Repository Password (leave blank to keep)';

  @override
  String lxcSummaryBasic(String p0, String p1) {
    return '$p0 container(s) • $p1 running';
  }

  @override
  String lxcSummaryWithPool(String p0, String p1, String p2) {
    return '$p0 container(s) • $p1 running • Pool $p2';
  }

  @override
  String s3SummaryBasic(String p0, String p1) {
    return '$p0 bucket(s) • $p1';
  }

  @override
  String s3SummaryWithRegion(String p0, String p1, String p2) {
    return '$p0 bucket(s) • $p1 • $p2';
  }

  @override
  String nfsSummaryRestricted(String p0) {
    return '$p0 exports • Access controlled';
  }

  @override
  String nfsSummaryUnrestricted(String p0, String p1) {
    return '$p0 exports • $p1 unrestricted';
  }

  @override
  String nfsNetworksHostsMeta(String p0, String p1) {
    return 'Networks: $p0 • Hosts: $p1';
  }

  @override
  String webshareSummaryCount(String p0, String p1, String p2) {
    return '$p0 WebShare(s)$p1$p2';
  }

  @override
  String get webshareTrueSearchTag => ' • TrueSearch On';

  @override
  String get webshareMcpTag => ' • AI MCP On';

  @override
  String acctUserProMeta(String p0, String p1, String p2) {
    return 'Shell: $p0 • SMB: $p1 • SSH Key: $p2';
  }

  @override
  String acctUserSimpleMeta(String p0, String p1) {
    return 'File Sharing: $p0 • Status: $p1';
  }

  @override
  String get acctUserSshSet => 'Set';

  @override
  String get acctUserSshNone => 'Not configured';

  @override
  String get acctUserLocked => 'Locked';

  @override
  String get acctUserActive => 'Active';

  @override
  String acctGroupSummary(String p0, String p1, String p2) {
    return '$p0 members$p1$p2';
  }

  @override
  String get acctGroupSmbTag => ' • SMB';

  @override
  String get acctGroupBuiltinTag => ' • Built-in';

  @override
  String get acctGroupMembersNone => 'None';

  @override
  String get statusEnabled => 'Enabled';

  @override
  String get statusClosed => 'Off';

  @override
  String get statusOff => 'Off';

  @override
  String get statusDefault => 'Default';

  @override
  String acctGroupMembersList(String p0) {
    return 'Members: $p0';
  }

  @override
  String get appsDescQbittorrent =>
      'Clean BT / PT downloader saving straight to your Shared Space (powered by Official TrueNAS Catalog).';

  @override
  String get appsDescOpenlist =>
      'Aggregate cloud drives and WebDAV alongside your local NAS folders in one web portal.';

  @override
  String get syncCustomFolderIdHide => 'Hide';

  @override
  String get syncCustomFolderIdShow => 'Custom ID';

  @override
  String composeBlockedProtectedMount(String p0) {
    return 'Blocked: mount path $p0 belongs to a Read-Only Protected dataset (native ACL). Choose a writable Shared Space or switch to a Docker named volume.';
  }

  @override
  String get connLanHostHint => '192.168.1.50 or 192.168.1.50:8443';

  @override
  String get connRemoteHostHint => 'nas.tailnet.ts.net or nas.example.com:8443';

  @override
  String appEditProtectedBindWarn(String p0) {
    return 'Note: Mounting Read-Only Protected dataset(s) ($p0) — native ACLs will NOT be modified.';
  }

  @override
  String get catFieldHintPrivatePwd =>
      'Auto-generated strong random password managed internally by the app; usually no manual record needed.';

  @override
  String get catFieldHintImageVer =>
      'Keep the official recommended version; avoid downgrading across major releases.';

  @override
  String get catFieldHintMl =>
      'Enables local face recognition and smart search (uses extra RAM and CPU/GPU).';

  @override
  String get dryRunConfirmDestructive => 'Run Now';

  @override
  String get cmdSecAssets => 'LIVE NAS ASSETS';

  @override
  String get cmdSecActions => 'QUICK COMMANDS';

  @override
  String get cmdSecPages => 'PAGES';

  @override
  String get cmdSearchPlaceholder =>
      'Search pools, shares, VMs, NICs, quick commands or pages...';

  @override
  String get cmdClearSearch => 'Clear search';

  @override
  String get cmdCloseEsc => 'Close (Esc)';

  @override
  String get cmdNoMatches =>
      'No matching assets or commands. Try \"storage\", \"backup\", \"readonly\", \"vm\", or \"network\".';

  @override
  String get cmdBadgePro => 'PRO';

  @override
  String get cmdHintMove => 'Move';

  @override
  String get cmdHintRun => 'Run';

  @override
  String cmdMatchCount(String p0) {
    return '$p0 matches';
  }

  @override
  String get cmdDiskUnused => 'Unused';

  @override
  String cmdAssetPoolTitle(String p0) {
    return 'Pool · $p0';
  }

  @override
  String cmdAssetPoolSub(String p0, String p1) {
    return '$p0 · $p1% used · Jump to bays';
  }

  @override
  String cmdAssetPoolKw(String p0, String p1) {
    return 'pool zfs storage $p0 $p1';
  }

  @override
  String cmdAssetDiskTitle(String p0, String p1) {
    return 'Disk · $p0 ($p1)';
  }

  @override
  String cmdAssetDiskKw(String p0) {
    return 'disk drive bay smart nvme hdd ssd $p0';
  }

  @override
  String cmdAssetShareTitle(String p0) {
    return 'Share · $p0';
  }

  @override
  String cmdAssetShareKw(String p0) {
    return 'share smb folder $p0';
  }

  @override
  String cmdAssetAppTitle(String p0) {
    return 'App · $p0';
  }

  @override
  String get cmdAssetAppUpgradeTag => ' · Upgrade available';

  @override
  String cmdAssetAppKw(String p0) {
    return 'app docker container $p0';
  }

  @override
  String cmdAssetVmTitle(String p0) {
    return 'VM · $p0';
  }

  @override
  String cmdAssetVmKw(String p0) {
    return 'vm kvm $p0';
  }

  @override
  String cmdAssetLxcTitle(String p0) {
    return 'LXC · $p0';
  }

  @override
  String cmdAssetLxcKw(String p0) {
    return 'lxc container $p0';
  }

  @override
  String cmdAssetNicTitle(String p0) {
    return 'NIC · $p0';
  }

  @override
  String cmdAssetNicKw(String p0) {
    return 'nic interface network ip $p0';
  }

  @override
  String cmdAssetSvcTitle(String p0) {
    return 'Service · $p0';
  }

  @override
  String cmdAssetSvcKw(String p0) {
    return 'service daemon $p0';
  }

  @override
  String get cmdActCareTitle => 'Open Recommended Care Pack';

  @override
  String get cmdActCareSub =>
      'Configure timezone, NTP, HTTPS, Scrub & Auto-TRIM in 1 flow';

  @override
  String get cmdActCareKw => 'care pack scrub trim smart ntp https';

  @override
  String get cmdActRefreshTitle => 'Refresh All NAS Telemetry';

  @override
  String get cmdActRefreshSub =>
      'Force refresh pools, shares, apps & system alerts';

  @override
  String get cmdActRefreshKw => 'refresh reload sync';

  @override
  String get cmdActLockRoTitle => 'Lock Read-Only Safety Mode';

  @override
  String get cmdActUnlockRoTitle => 'Unlock Full Admin';

  @override
  String get cmdActLockRoSub =>
      'Lock all writes locally without wiping cached views';

  @override
  String get cmdActUnlockRoSub => 'Restore write access for the active server';

  @override
  String get cmdActRoKw => 'readonly lock unlock safe';

  @override
  String get cmdActRestartSmbTitle => 'Restart SMB File Sharing Service';

  @override
  String get cmdActRestartSmbSub =>
      'Preview & restart SMB daemon to refresh share sessions';

  @override
  String get cmdActRestartSmbKw => 'restart smb cifs service';

  @override
  String get cmdActRestartSmbOk => 'SMB service restarted';

  @override
  String cmdActScrubTitle(String p0) {
    return 'Inspect & Scrub Pool \"$p0\"';
  }

  @override
  String get cmdActScrubSub => 'Jump directly to pool bays to run ZFS Scrub';

  @override
  String cmdActScrubKw(String p0) {
    return 'scrub pool verify $p0';
  }

  @override
  String get cmdActActivityTitle => 'Open Activity Center (Alerts & Jobs)';

  @override
  String get cmdActActivitySub =>
      'Inspect active alerts, live running jobs & error details';

  @override
  String get cmdActActivityKw => 'activity alert job task queue';

  @override
  String get cmdActThemeTitle => 'Toggle Light / Dark Theme';

  @override
  String get cmdActThemeSub =>
      'Switch immediately between Light and Dark appearance';

  @override
  String get cmdActThemeKw => 'theme dark light mode appearance';

  @override
  String get cmdActWebuiTitle => 'Open TrueNAS Native WebUI';

  @override
  String get cmdActWebuiKw => 'native webui truenas browser';

  @override
  String get cmdActModeTitle => 'Toggle Simple / Pro Workspace Mode';

  @override
  String get cmdActModeSub =>
      'Switch immediately between Simple plain-language deck and Pro cockpit';

  @override
  String get cmdActModeKw => 'mode simple pro technical toggle';

  @override
  String get cmdNavOverviewTitle => 'Overview & System Pulse';

  @override
  String get cmdNavOverviewSub =>
      'Health status, live CPU/RAM/NIC pulse & active alerts';

  @override
  String get cmdNavOverviewKw => 'overview dashboard pulse cpu ram arc alerts';

  @override
  String get cmdNavPoolsTitle => 'Storage Pools & Drive Bays';

  @override
  String get cmdNavPoolsSub =>
      'Pool capacity, drive bays, guided replacement & Scrub';

  @override
  String get cmdNavPoolsKw => 'storage pool disk bay scrub trim zfs';

  @override
  String get cmdNavDatasetsTitle => 'Datasets & ZVOLs (Encrypted Unlock)';

  @override
  String get cmdNavDatasetsSub =>
      'Hierarchical ZFS datasets, ZVOLs & encrypted dataset unlock';

  @override
  String get cmdNavDatasetsKw =>
      'dataset zvol zfs tree quota unlock lock encryption';

  @override
  String get cmdNavBackupTitle => 'Backup & Sync (3-2-1 Data Protection)';

  @override
  String get cmdNavBackupSub =>
      'Periodic snapshots, Cloud Sync, Restic, ZFS Replication & Rsync';

  @override
  String get cmdNavBackupKw =>
      'backup snapshot cloudsync restic replication rsync 321';

  @override
  String get cmdNavSmartTitle => 'Scheduled S.M.A.R.T. Disk Self-Tests';

  @override
  String get cmdNavSmartSub =>
      'Short, Long & Conveyance scheduled SMART self-tests';

  @override
  String get cmdNavSmartKw =>
      'smart smartctl short long conveyance disk health';

  @override
  String get cmdNavSpacesTitle => 'Shared Folders (SMB)';

  @override
  String get cmdNavSpacesSub =>
      'Shared folders, file browser, connection cards & version history';

  @override
  String get cmdNavSpacesKw =>
      'smb share folder space time machine file browser';

  @override
  String get cmdNavAccountsTitle => 'Family Members / Users & Groups';

  @override
  String get cmdNavAccountsSub =>
      'Manage users, passwords, SSH public keys & local groups';

  @override
  String get cmdNavAccountsKw =>
      'user group account family member ssh key gid pgid';

  @override
  String get cmdNavNfsTitle => 'NFS Shares, Block Storage & S3';

  @override
  String get cmdNavNfsSub =>
      'Manage NFS exports, iSCSI/NVMe-oF targets & Native S3 buckets';

  @override
  String get cmdNavNfsKw =>
      'nfs iscsi nvme block s3 minio proxmox linux export';

  @override
  String get cmdNavAppsTitle => 'App Center (My Apps & Curated Scenarios)';

  @override
  String get cmdNavAppsSub =>
      'Installed apps, remote access, photos, media & official catalog';

  @override
  String get cmdNavAppsKw =>
      'app docker jellyfin immich tailscale zerotier qbittorrent syncthing';

  @override
  String get cmdNavVmsTitle => 'Virtualization (KVM VMs & LXC Containers)';

  @override
  String get cmdNavVmsSub =>
      'Manage KVM VMs, noVNC console, devices & TrueNAS 27.0 LXC';

  @override
  String get cmdNavVmsKw =>
      'vm kvm qemu lxc container virtual machine haos openwrt windows novnc incus';

  @override
  String get cmdNavNotifTitle => 'Alerts & UPS Power Protection';

  @override
  String get cmdNavNotifSub =>
      'Email/Telegram alerts and USB UPS graceful auto-shutdown';

  @override
  String get cmdNavNotifKw =>
      'mail email smtp alert telegram slack ups battery power';

  @override
  String get cmdNavAuditTitle => 'Security Audit (21 Checks) & Config Vault';

  @override
  String get cmdNavAuditSub =>
      '21-check security audit, encrypted config backup/restore & diff';

  @override
  String get cmdNavAuditKw =>
      'audit security score config vault backup restore diff';

  @override
  String get cmdNavServicesTitle =>
      'System Services (SMB / SSH / UPS / NFS / FTP)';

  @override
  String get cmdNavServicesSub =>
      'Start/stop daemons, autostart and SSH anti-lockout hardening';

  @override
  String get cmdNavServicesKw => 'service daemon ssh smb nfs ftp ups iscsi';

  @override
  String get cmdNavNetworkTitle =>
      'Network Settings (Static IP / DNS / 60s Anti-Lockout)';

  @override
  String get cmdNavNetworkSub =>
      'Static IP, DNS presets, VM bridge br0 & 60s rollback protection';

  @override
  String get cmdNavNetworkKw =>
      'network ip static dhcp dns gateway bridge br0 vlan route';

  @override
  String get cmdNavAutoTitle => 'Automation Scripts & Boot Environments';

  @override
  String get cmdNavAutoSub =>
      'Cron jobs, Init/Shutdown scripts, Boot pool scrub & OS rollback';

  @override
  String get cmdNavAutoKw =>
      'cron init shutdown script boot environment rollback wol';

  @override
  String get cmdNavSecurityTitle =>
      'Account Security, 2FA & TLS/ACME Certificates';

  @override
  String get cmdNavSecuritySub =>
      '2FA TOTP QR binding, WebUI TLS certificates & ACME DNS-01';

  @override
  String get cmdNavSecurityKw =>
      '2fa totp qr tls ssl cert certificate acme cloudflare';

  @override
  String get cmdNavGeneralTitle =>
      'System General, Power, API Keys & API Compat';

  @override
  String get cmdNavGeneralSub =>
      'Timezone, NTP, HTTPS, Power, API Keys & core.get_methods matrix';

  @override
  String get cmdNavGeneralKw =>
      'general timezone ntp https port api key compat reboot shutdown';

  @override
  String get cmdNavSettingsTitle => 'Client Preferences';

  @override
  String get cmdNavSettingsSub =>
      'Workspace mode, refresh rate, theme, language & saved servers';

  @override
  String get cmdNavSettingsKw =>
      'settings preferences theme dark language refresh tofu';

  @override
  String get opsOn => 'ON';

  @override
  String get poolStatusSuspended => 'Suspended / I/O Halted';

  @override
  String get jobProgressStreamInterrupted =>
      'The connection ended before TrueNAS reported a final result. Check Recent Activity or refresh to verify the task status.';

  @override
  String get tofuKeychainUnavailableTitle =>
      'Keychain Unavailable — Verify Certificate';

  @override
  String get tofuKeychainUnavailableBody =>
      'PoolDeck could not read the saved certificate fingerprint from your device keychain. To protect against interception, PoolDeck will not fall back to system root CAs. Verify the SHA-256 fingerprint below before continuing.';

  @override
  String get tofuKeychainLinuxHint =>
      'On Linux desktops, make sure your keyring service (for example gnome-keyring / Secret Service) is unlocked, then retry.';

  @override
  String get tofuRetryKeychainButton => 'Retry Keychain';

  @override
  String get tofuTrustSessionOnlyButton => 'Trust for This Session Only';

  @override
  String get vaultKeychainUnavailableTitle =>
      'Config Vault Locked (Keychain Unavailable)';

  @override
  String get vaultKeychainUnavailableBody =>
      'The OS keychain is currently unavailable, so PoolDeck cannot verify vault signatures or write new vault entries. Retry unlocking the keychain, or download a backup directly to a local file.';

  @override
  String get vaultDirectSaveBackupAction => 'Download & Save Directly to File';

  @override
  String get vaultIntegrityRestoreFromFileAction =>
      'Restore from Local .tar / .db File';

  @override
  String get vaultOpenFolderAction => 'Copy Vault Folder Path';

  @override
  String get protNoDatasetsAvailableHint =>
      'No storage pools or datasets are available yet. Create a storage pool first before adding this task.';

  @override
  String get vaultNoTargetsForNoteHint =>
      'No pools, spaces, or apps are available yet to attach a note.';

  @override
  String get manageDeleteProfileConfirmTitle => 'Delete Saved Server Profile?';

  @override
  String manageDeleteProfileConfirmBody(String p0) {
    return 'This permanently removes \"$p0\", its saved API key in the keychain, and its local config vault data on this device. Your TrueNAS server data will not be affected.';
  }

  @override
  String get tofuForgetPinConfirmTitle => 'Forget Trusted Certificate?';

  @override
  String tofuForgetPinConfirmBody(String p0) {
    return 'Next time you connect to \"$p0\", you will need to verify and trust its TLS SHA-256 fingerprint again.';
  }

  @override
  String get extStoreRemoveConfirmTitle => 'Remove External App Store?';

  @override
  String extStoreRemoveConfirmBody(String p0) {
    return 'Remove \"$p0\" from your synced catalog list? Already installed apps on TrueNAS are unaffected.';
  }

  @override
  String get copiedToClipboard => 'Copied to clipboard';

  @override
  String get opsNetmaskInvalidError =>
      'Enter a valid CIDR prefix length (1-32 for IPv4, 1-128 for IPv6).';

  @override
  String get vmInvalidNumericError => 'Enter a valid positive whole number.';

  @override
  String get bayReadCacheSimple => 'Read Cache';

  @override
  String get bayWriteLogSimple => 'Write Cache';

  @override
  String get bayDedupSimple => 'Dedup Table';

  @override
  String get bayHotSpareSimple => 'Hot Spare';

  @override
  String get mobNoDataLoaded => 'No data loaded yet';

  @override
  String get syncthingApiKeyRequired =>
      'Please enter the Syncthing REST API key.';

  @override
  String get syncthingHttpsTofu => 'HTTPS (Trusted Cert)';

  @override
  String syncthingActiveVaultsCount(String p0) {
    return 'Active Vaults ($p0)';
  }

  @override
  String get spaceCreatePoolFirst => 'Create a storage pool first.';

  @override
  String appUpgradeTargetVersion(String p0) {
    return 'Target version: $p0';
  }

  @override
  String driveIoErrorsSummary(String p0, String p1, String p2) {
    return 'Read: $p0 • Write: $p1 • Checksum: $p2';
  }

  @override
  String poolRawCapacityLabel(String p0) {
    return 'Raw $p0';
  }

  @override
  String extStoreAppsCount(String p0, String p1) {
    return '$p0 apps · $p1';
  }

  @override
  String get datasetEncryptedLocked => 'ENCRYPTED (LOCKED)';

  @override
  String datasetRecordSizeLabel(String p0) {
    return 'Record size: $p0';
  }

  @override
  String lxcDatasetLabel(String p0) {
    return 'Dataset: $p0';
  }

  @override
  String get poolDeckLogoSemantics => 'PoolDeck logo';

  @override
  String get demoServerDefaultName => 'Home TrueNAS (Demo)';

  @override
  String diskReplacementTooSmall(String p0, String p1) {
    return 'Too small ($p0 < required $p1)';
  }

  @override
  String svcSmbBrief(String p0, String p1) {
    return 'Apple: $p0 • Multi-channel: $p1';
  }

  @override
  String svcNfsBrief(String p0) {
    return 'Non-root mount: $p0';
  }

  @override
  String svcFtpBrief(String p0, String p1) {
    return 'Port $p0 • TLS: $p1';
  }

  @override
  String vmMaxSupportedVcpus(String p0) {
    return 'Max $p0 vCPU';
  }

  @override
  String get tlsStatusValid => 'Valid';

  @override
  String tlsDaysShort(String p0) {
    return '${p0}d';
  }

  @override
  String get opsAwsAccessKeyId => 'AWS Access Key ID';

  @override
  String get opsOvhAppKey => 'OVH Application Key';

  @override
  String get opsCloudflareApiToken => 'Cloudflare API Token';

  @override
  String get opsSecretAccessKey => 'Secret Access Key / Application Secret';

  @override
  String get opsOvhConsumerKey => 'OVH Consumer Key';

  @override
  String get opsSmtpSsl465 => 'SSL / Implicit TLS (465)';

  @override
  String get opsSmtpTls587 => 'STARTTLS / TLS (587)';

  @override
  String get opsSmtpPlain25 => 'Plain (25 — LAN Relay only)';

  @override
  String get opsWarningRecommended => 'WARNING (Recommended)';

  @override
  String get opsIncomingWebhookUrl => 'Incoming Webhook URL';

  @override
  String get opsDefaultLabel => 'DEFAULT';

  @override
  String get opsTotpWindowStrict => '0 (Strict 30s)';

  @override
  String get opsTotpWindowRecommended => '1 (±30s, Recommended)';

  @override
  String get opsHttpPortLabel => 'HTTP Port';

  @override
  String get opsHttpsPortLabel => 'HTTPS Port';

  @override
  String get opsNtpPreferPrefix => 'Prefer • ';

  @override
  String get opsStandardLabel => 'Standard';

  @override
  String opsGatewayPrefix(String p0) {
    return 'GW $p0';
  }

  @override
  String get opsIpv4Dhcp => 'IPv4 DHCP';

  @override
  String get s3AccessKeyIdLabel => 'Access Key ID';

  @override
  String get s3SecretAccessKeyLabel => 'Secret Access Key';

  @override
  String get smbDefaultShareParams => 'Default share parameters';

  @override
  String get smbLegacyShareParams => 'Legacy share parameters';

  @override
  String get smbMultiUserTimeMachine => 'Multi-user Time Machine';

  @override
  String get smbPermFull => 'Full Control';

  @override
  String get smbPermChange => 'Read & Write';

  @override
  String get tooltipShowPassword => 'Show password';

  @override
  String get tooltipHidePassword => 'Hide password';

  @override
  String get tooltipClearSearch => 'Clear search';

  @override
  String get tooltipCopyDeviceId => 'Copy Device ID';

  @override
  String get tooltipCloseSheet => 'Close panel';

  @override
  String get opsActionFailedFallback => 'Operation failed';

  @override
  String get opsServiceDown => 'DOWN';

  @override
  String get opsInterfacePhysical => 'PHYSICAL';

  @override
  String get acctDeleteAction => 'Delete';

  @override
  String acctResetPasswordTitle(String p0) {
    return 'Reset Password: $p0';
  }

  @override
  String get actAbortJobConfirm => 'Abort Job';

  @override
  String get appEdInvalidComposeYamlHint => 'Invalid Compose YAML';

  @override
  String get appHubCuratedTab => 'Curated';

  @override
  String get appHubOfficialTruenasCatalogBadge => 'Official TrueNAS Catalog';

  @override
  String appHubStoresCount(String p0) {
    return 'Stores ($p0)';
  }

  @override
  String get appHubSyncOfficialCatalogAction => 'Sync Official Catalog';

  @override
  String appHubTruenasOfficialCount(String p0) {
    return 'TrueNAS Official ($p0)';
  }

  @override
  String get appWizDismissBanner => 'Dismiss';

  @override
  String get appWizEnterAValidTailscaleMagicdnsHint =>
      'Enter a valid Tailscale MagicDNS hostname or 100.x IP first.';

  @override
  String get auditCheckStatusActive => 'Active';

  @override
  String auditCheckActiveChannelsCount(Object p0) {
    return '$p0 active';
  }

  @override
  String auditCheckHealthyVmsCount(Object p0) {
    return '$p0 healthy';
  }

  @override
  String auditCheckHealthyAppsCount(Object p0) {
    return '$p0 healthy';
  }

  @override
  String auditCheckUpToDateVersion(Object p0) {
    return 'Up to date ($p0)';
  }

  @override
  String bayFreeAmount(String p0) {
    return '$p0 free';
  }

  @override
  String get connSavePasswordInOsKeychainZeroNas =>
      'Save password in OS Keychain (zero NAS writes)';

  @override
  String get connLoginUsername => 'Username';

  @override
  String get deskCheckingUpdates => 'Checking…';

  @override
  String deskCritCount(String p0) {
    return '$p0 Crit';
  }

  @override
  String get deskManageAction => 'Manage';

  @override
  String deskSharesAppsSummary(String p0, String p1) {
    return '$p0 Shares · $p1 Apps';
  }

  @override
  String get fbrUploadFileAction => 'Upload';

  @override
  String get mobAlertsUpsItem => 'Alerts & UPS';

  @override
  String get mobImportPoolAction => 'Import';

  @override
  String get netPlanCloneBootEnvironmentStep => 'Clone boot environment';

  @override
  String netPlanCreateCronJobStep(Object p0) {
    return 'Create cron job \"$p0\"';
  }

  @override
  String netPlanDeleteCronJobStep(Object p0) {
    return 'Delete cron job #$p0';
  }

  @override
  String netPlanUpdateCronJobStep(Object p0) {
    return 'Update cron job #$p0';
  }

  @override
  String get opsStatusActive => 'Active';

  @override
  String get opsAddInitShutdownScriptAction => 'Add Init / Shutdown Script';

  @override
  String get opsAlertChannelName => 'Channel Name';

  @override
  String opsCompatibleCount(String p0) {
    return 'Compatible ($p0)';
  }

  @override
  String get opsConfigureParams => 'Configure';

  @override
  String opsDaysLeftInline(String p0) {
    return ' · ${p0}d left';
  }

  @override
  String get opsDescriptionNote => 'Description';

  @override
  String get opsDescriptionDetail => 'Description';

  @override
  String get opsDescriptionInterface => 'Description';

  @override
  String get opsDomShort => 'Day of Month (DoM)';

  @override
  String get opsDowShort => 'Day of Week (DoW)';

  @override
  String get opsEnabledStatus => 'Enabled';

  @override
  String get opsEnabledScript => 'Enabled';

  @override
  String get opsHourlySummary => 'Hourly';

  @override
  String opsLockedCount(String p0) {
    return 'Locked ($p0)';
  }

  @override
  String get opsMgmtNicLabel => 'Mgmt NIC';

  @override
  String get opsStatusOff => 'Off';

  @override
  String get opsPlanCreateAlertServiceStep => 'Create alert service';

  @override
  String get opsPlanDeleteAlertServiceStep => 'Delete alert service';

  @override
  String get opsPlanDeleteNtpServerStep => 'Delete NTP server';

  @override
  String get opsPlanUpdateAlertServiceStep => 'Update alert service';

  @override
  String get opsPlanUpdateNtpServerStep => 'Update NTP server';

  @override
  String get opsFieldRequired => 'Required';

  @override
  String get opsStaticIpRequired => 'Required';

  @override
  String get opsTargetNetworkRequired => 'Required';

  @override
  String get opsGatewayIpRequired => 'Required';

  @override
  String get opsScriptPathRequired => 'Required';

  @override
  String get opsShellCommandLabel => 'Shell Command';

  @override
  String get opsTimeoutSecondsShort => 'Timeout (s)';

  @override
  String get opsTimeoutSecondsLabel => 'Command Timeout (s)';

  @override
  String get prot321BackupWizardTitle => '3-2-1 Backup Wizard';

  @override
  String get protAddSshCredential => 'Add';

  @override
  String protCloudCredentialsSshKeychainSummary(String p0, String p1) {
    return '$p0 Cloud Credentials • $p1 SSH Keychain';
  }

  @override
  String get protReplicationDirection => 'Direction';

  @override
  String get protEnabledReplication => 'Enabled';

  @override
  String get protEnabledTask => 'Enabled';

  @override
  String get protEnabledScheduled => 'Enabled';

  @override
  String get protEncryptedCloudBackupOption => 'Encrypted Cloud Backup';

  @override
  String get protPausedBadge => 'PAUSED';

  @override
  String protPlanCreateRsyncTaskStep(Object p0) {
    return 'Create rsync task \"$p0\"';
  }

  @override
  String protPlanDeleteCloudCredentialStep(Object p0) {
    return 'Delete cloud credential #$p0';
  }

  @override
  String protPlanDeleteRsyncTaskStep(Object p0) {
    return 'Delete rsync task #$p0';
  }

  @override
  String protPlanUpdateRsyncTaskStep(Object p0) {
    return 'Update rsync task #$p0';
  }

  @override
  String get protRemoteHostIp => 'Remote Host';

  @override
  String get protRunNowSync => 'Run Now';

  @override
  String get protRunNowReplicate => 'Run Now';

  @override
  String get protSshConnectionCred => 'SSH Connection';

  @override
  String get protTargetDatasetPath => 'Target Dataset';

  @override
  String get protTaskEnabledSchedule => 'Schedule enabled';

  @override
  String get psWizPasswordMinLengthError =>
      'Password must be at least 4 characters.';

  @override
  String sharePlanCreateGroupStep(Object p0) {
    return 'Create group \"$p0\"';
  }

  @override
  String get sharePlanCreateS3BucketStep => 'Create S3 bucket';

  @override
  String sharePlanDeleteGroupStep(Object p0) {
    return 'Delete group #$p0';
  }

  @override
  String get sharePlanDeleteS3AccessKeyStep => 'Delete S3 access key';

  @override
  String get sharePlanDeregisterS3BucketStep => 'Deregister S3 bucket';

  @override
  String sharePlanExpandPoolStep(Object p0) {
    return 'Expand pool \"$p0\"';
  }

  @override
  String sharePlanUpdateGroupStep(Object p0) {
    return 'Update group #$p0';
  }

  @override
  String get sharePlanUpdateS3BucketStep => 'Update S3 bucket';

  @override
  String sharePlanUpdateSmbShareStep(Object p0) {
    return 'Update SMB share #$p0';
  }

  @override
  String sharePlanUpdateUserStep(Object p0) {
    return 'Update user \"$p0\"';
  }

  @override
  String get shrEnabledShare => 'Enabled';

  @override
  String get vaultExportBackupAction => 'Export Backup';

  @override
  String get vaultIgnoredBadge => 'IGNORED';

  @override
  String vaultNoteWithValue(String p0) {
    return 'Note: $p0';
  }

  @override
  String vaultUploadedToTruenasSystemWillReboot(String p0) {
    return 'Uploaded \"$p0\" to TrueNAS; system will reboot to apply';
  }

  @override
  String get virtAutostartOnBootLabel => 'Autostart on boot';

  @override
  String get virtBootloaderMode => 'Bootloader';

  @override
  String get virtCoresField => 'Cores';

  @override
  String get virtDevicesUnit => 'devices';

  @override
  String get virtEditConfig => 'Edit';

  @override
  String get virtGlobalLxcSettingsTitle => 'Global LXC Settings';

  @override
  String get virtMemoryMibField => 'Memory (MiB)';

  @override
  String get virtThreadsField => 'Threads';

  @override
  String get virtVcpusField => 'vCPUs';

  @override
  String vmPlanCloneVmStep(Object p0, Object p1) {
    return 'Clone VM #$p0 -> $p1';
  }

  @override
  String vmPlanDeleteVmStep(Object p0) {
    return 'Delete VM #$p0';
  }

  @override
  String get vmPlanForceKillContainerStep => 'Force kill container';

  @override
  String get vmPlanGracefullyStopContainerStep => 'Gracefully stop container';

  @override
  String vmPlanUpdateVmStep(Object p0) {
    return 'Update VM #$p0';
  }

  @override
  String get accessLockBannerClientReadOnly =>
      'Read-Only Inspection Mode is active: you can inspect settings safely, and write actions stay locked until you unlock Full Management from the top bar.';

  @override
  String get accessLockBannerServerReadOnly =>
      'Connected with a TrueNAS server read-only account: all write and modification actions are disabled by server permissions. Sign in with an administrator account to make changes.';

  @override
  String get accessLockBannerServerRbacDenied =>
      'Your TrueNAS account role does not permit this write operation. Sign in with an administrator account or grant the required role in TrueNAS.';

  @override
  String get accessLockBannerApiIncompatible =>
      'This write operation is locked because the connected TrueNAS API schema differs from PoolDeck\'s expected contract. Use the native TrueNAS WebUI instead.';

  @override
  String get accessLockBadgeClientReadOnly => 'Read-Only';

  @override
  String get accessLockBadgeServerReadOnly => 'Server Read-Only';

  @override
  String get accessLockBadgeServerRbacDenied => 'Role Restricted';

  @override
  String get accessLockBadgeApiIncompatible => 'API Guard Locked';

  @override
  String get readOnlyDowngradedUnlockTooltip =>
      'Server-enforced Read-Only session — click to re-authenticate and unlock Full Management.';

  @override
  String get opsRbacScopedOk => 'Role Scope OK';

  @override
  String opsConnectedWithDelegatedRole(String p0) {
    return 'Connected with a delegated TrueNAS role: core.get_methods exposes only methods granted to your account. Items marked \"RBAC\" are restricted by role policy rather than incompatible with $p0.';
  }

  @override
  String get sysUpdateSheetTitle => 'System Update Status';

  @override
  String get sysUpdateCurrentVersionLabel => 'Current Version';

  @override
  String get sysUpdateTargetVersionLabel => 'Available Update';

  @override
  String get sysUpdateReleaseNotesTitle => 'Official Release Notes';

  @override
  String get sysUpdateReleaseNotesEmpty =>
      'No release notes were returned by TrueNAS for this version.';

  @override
  String get sysUpdateUpToDateDetail =>
      'Your TrueNAS appliance is already running the latest official release on its configured update train.';

  @override
  String get sysUpdateRecheckAction => 'Re-check Updates';

  @override
  String get sysUpdatePreviewInstallAction => 'Preview & Install Update';

  @override
  String appEdInspectComposeTitle(String p0) {
    return 'Inspect Compose: $p0';
  }

  @override
  String get tmSafeCloneReadOnlyHint =>
      'Safe Clone is unavailable while write actions are locked; switch to Full Management with an authorized account to clone snapshots.';

  @override
  String get appUpgradeChangelogTitle => 'Upgrade Changelog';

  @override
  String get fbrMarkdownRendered => 'Rendered';

  @override
  String get fbrMarkdownSource => 'Raw Source';

  @override
  String mdPreviewTruncatedNotice(String p0) {
    return 'Content exceeds safe preview limits (up to $p0 KB) — showing the first section only.';
  }

  @override
  String appHubMoreCategories(String p0) {
    return 'More (+$p0)';
  }

  @override
  String get uiScrollLeft => 'Scroll left';

  @override
  String get uiScrollRight => 'Scroll right';

  @override
  String actOpenDestination(String p0) {
    return 'Open $p0';
  }

  @override
  String get appKeychainDiagnosticHint =>
      'Ensure your OS keychain service is unlocked and accessible (macOS Keychain Access, Linux Secret Service / gnome-keyring, or Android/Windows credential store), then retry.';

  @override
  String get extStUnsafeSymlinkRejected =>
      'Store archive rejected: symbolic links are not permitted in external app store ZIP archives.';

  @override
  String get extStArchiveSecurityRejected =>
      'Store archive failed security validation (unsafe path, excessive entries, or decompression limit exceeded).';

  @override
  String get composeRiskBuildDirectiveTitle =>
      'HIGH RISK: Local host build directive (build:)';

  @override
  String composeRiskBuildDirectiveDesc(Object p0, Object p1) {
    return 'Service \"$p0\" declares a local build context$p1, which can read arbitrary host files or execute build commands on TrueNAS.';
  }

  @override
  String get composeRiskExtendsDirectiveTitle =>
      'HIGH RISK: External Compose file inheritance (extends:)';

  @override
  String composeRiskExtendsDirectiveDesc(Object p0, Object p1) {
    return 'Service \"$p0\" uses extends$p1 to inherit external Compose definitions that cannot be fully audited before deployment.';
  }

  @override
  String get composeRiskWritableVarLogTitle =>
      'HIGH RISK: Writable host log directory (/var/log)';

  @override
  String composeRiskWritableVarLogDesc(Object p0, Object p1) {
    return 'Service \"$p0\" mounts host log directory$p1 without read-only (:ro), allowing containers to tamper with or fill TrueNAS system logs.';
  }

  @override
  String get appLogsStreamDisconnected => 'Live log stream disconnected.';

  @override
  String get appLogsReconnect => 'Reconnect';

  @override
  String get bioErrCanceled => 'Biometric authentication was canceled.';

  @override
  String get bioErrNotEnrolled =>
      'No biometrics or device screen lock is set up on this device. Configure one in system settings first.';

  @override
  String get bioErrLockedOut =>
      'Biometric authentication is temporarily locked after too many attempts. Wait a moment or unlock your device first.';

  @override
  String get bioErrUnavailable =>
      'Biometric authentication is currently unavailable on this device.';

  @override
  String get shortcutReadOnlyLockedNotice => 'Switched to Read-Only Safe Mode.';

  @override
  String get readOnlyUnlockedNotice => 'Full management mode unlocked';

  @override
  String tmPolicySavedNotice(String preset) {
    return 'Updated automatic snapshot policy: $preset';
  }

  @override
  String get shortcutServerReadOnlyCannotUnlock =>
      'This session is enforced read-only by TrueNAS. Sign in with an administrator account to unlock write actions.';

  @override
  String get settingsAppVersionLabel => 'App Version';

  @override
  String get settingsCheckForUpdates => 'Check for Updates';

  @override
  String get settingsCheckingForUpdates => 'Checking for updates…';

  @override
  String get settingsUpdateZeroTelemetryNote =>
      'On-demand only — never checks in the background and sends no device identifiers.';

  @override
  String get settingsUpToDate => 'You are running the latest PoolDeck release.';

  @override
  String get settingsUpdateAvailableTitle => 'PoolDeck Update Available';

  @override
  String settingsUpdateAvailableSubtitle(String version) {
    return 'Version $version is available on GitHub Releases.';
  }

  @override
  String get settingsOpenGithubRelease => 'Open GitHub Release';

  @override
  String get settingsUpdatesManagedByPlay =>
      'Updates are managed by Google Play.';

  @override
  String get settingsUpdateRateLimited =>
      'GitHub rate limit reached. Please try again later.';

  @override
  String get settingsUpdateCheckFailed =>
      'Could not check for updates. Verify your network connection and try again.';

  @override
  String settingsUpdateCurrentVersion(String version) {
    return 'Installed: $version';
  }

  @override
  String settingsUpdateLatestVersion(String version) {
    return 'Latest: $version';
  }

  @override
  String settingsUpdatePublishedAt(String date) {
    return 'Published: $date';
  }

  @override
  String get settingsUpdateReleaseNotes => 'Release Notes';

  @override
  String get wireJobStateDetached => 'HANDED OFF';

  @override
  String get jobProgressRunInBackground => 'Run in Background';

  @override
  String get jobProgressViewBackgroundJobs => 'View Background Jobs';

  @override
  String get jobProgressCopyErrorDetail => 'Copy error detail';

  @override
  String get jobProgressFailedGenericDetail =>
      'TrueNAS reported a failure without additional details. Open Background Jobs for full task logs.';

  @override
  String get jobProgressDetachedNotice =>
      'This task was handed off to TrueNAS in the background (or finished quickly). Check Activity Center → Background Jobs to confirm the final outcome.';

  @override
  String jobMovedToBackgroundToast(String title) {
    return '\"$title\" is running in the TrueNAS background. Check Activity Center → Background Jobs for progress.';
  }

  @override
  String jobBackgroundCompletedToast(String title) {
    return 'Background task \"$title\" completed.';
  }

  @override
  String jobBackgroundFinishedCheckToast(String title) {
    return 'Background task \"$title\" finished or was handed off. Check Background Jobs for details.';
  }

  @override
  String jobScrubDispatchedToast(String poolName) {
    return 'Started online ZFS scrub on pool \"$poolName\" in the background.';
  }

  @override
  String get uiScrollForMore => 'Scroll for more';

  @override
  String get bannerAuthFailedTitle => 'Saved credentials rejected by TrueNAS';

  @override
  String get bannerUpdateCredentialsAction => 'Update Credentials';

  @override
  String get tofuMismatchMitmRisk =>
      'If you did NOT just reinstall TrueNAS or replace its certificate, do NOT continue — someone on the network may be impersonating your NAS.';

  @override
  String get tofuFingerprintCopied => 'Certificate fingerprint copied.';

  @override
  String get connHostRequiredError => 'Please enter the LAN IP or hostname.';

  @override
  String get connPasswordRequiredError => 'Please enter your password.';

  @override
  String get connApiKeyRequiredError => 'Please enter an API key.';

  @override
  String get acctGroupNameRequiredError => 'Please enter a group name.';

  @override
  String get acctInvalidGidError =>
      'GID must be a positive integer (e.g. 3000).';

  @override
  String get catFieldHintAdminPwd =>
      'Auto-generated login password — reveal and copy it now, or enter your own password.';

  @override
  String get catAdditionalMountRequiredHint =>
      'This app requires at least one host folder mount before installation.';

  @override
  String get catAdditionalMountRequiredError =>
      'Please add at least one folder mount.';

  @override
  String get healthOfflineStaleTitle => 'Showing Offline Cached Snapshot';

  @override
  String get healthOfflineStaleSubtitle =>
      'Reconnect to refresh live pool, drive, and alert status.';

  @override
  String healthAllGoodWithInfoSubtitle(int count) {
    return 'Pools and drives are healthy · $count general notice(s) to review.';
  }

  @override
  String get guardrailSessionReadOnlyLabel => 'Session Read-Only';

  @override
  String get diskHealthBadgeRemoved => 'Drive Removed';

  @override
  String get diskHealthBadgeOffline => 'Drive Offline';

  @override
  String bayIoErrorsCompact(int r, int w, int c) {
    return 'R:$r W:$w C:$c';
  }

  @override
  String datasetCompressionLabel(String val) {
    return 'Compression: $val';
  }

  @override
  String get lxcBridgeAutoLabel => 'Automatic (Managed Bridge)';

  @override
  String get tmLabelAsciiHint => 'Optional English note (e.g. before-cleanup)';

  @override
  String get tmLabelNonAsciiNotice =>
      'ZFS snapshot names support ASCII letters, digits, \'-\' and \'_\' only; non-ASCII characters are ignored.';

  @override
  String auditBaselineApplicableCount(int applicable, int total) {
    return 'Home Baseline ($applicable/$total)';
  }

  @override
  String get nicLinkStateUnknown => 'Unknown';

  @override
  String get sec2faStep2PlaceholderTitle =>
      'Step 2: Scan QR Code & Verify 6-Digit Code';

  @override
  String get sec2faStep2PlaceholderBody =>
      'Complete Step 1 first to generate your personal secret, then scan it in your authenticator app before enabling global 2FA.';

  @override
  String get serverSwitcherDangerPowerSection =>
      'Host Power Actions (Reboot / Shutdown)';

  @override
  String get alertLocalizedSystemUpdateAvailable =>
      'A TrueNAS system update is available. Open System → Update to review and install.';

  @override
  String alertLocalizedPoolDegraded(String pool) {
    return 'Storage pool \"$pool\" is DEGRADED — one or more drives are missing or unhealthy. Data is still readable, but redundancy is reduced; replace the affected drive promptly.';
  }

  @override
  String alertLocalizedDemoScrubPending(String pool) {
    return 'Monthly data health check (ZFS scrub) has not run for pool \"$pool\" in over 30 days.';
  }

  @override
  String alertLocalizedDemoSmartTemp(String disk) {
    return 'Drive $disk reported elevated temperature or SMART health warnings. Inspect drive details and back up important data.';
  }

  @override
  String get catHostNetworkingPlainHint =>
      'Uses the NAS host network directly (shares NAS IP & ports)';
}

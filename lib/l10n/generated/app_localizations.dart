import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck'**
  String get appTitle;

  /// No description provided for @appTagline.
  ///
  /// In en, this message translates to:
  /// **'Plain-language local control deck for TrueNAS'**
  String get appTagline;

  /// No description provided for @navOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get navOverview;

  /// No description provided for @navSpaces.
  ///
  /// In en, this message translates to:
  /// **'Spaces'**
  String get navSpaces;

  /// No description provided for @navApps.
  ///
  /// In en, this message translates to:
  /// **'Apps'**
  String get navApps;

  /// No description provided for @navDevice.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get navDevice;

  /// No description provided for @navStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get navStorage;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get navSettings;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Meet PoolDeck'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your official TrueNAS 25.04+ server in plain English — 100% local, zero OS changes, full official updates.'**
  String get onboardingWelcomeSubtitle;

  /// No description provided for @onboardingScanLan.
  ///
  /// In en, this message translates to:
  /// **'Scan Local Network'**
  String get onboardingScanLan;

  /// No description provided for @onboardingScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning your local network for TrueNAS...'**
  String get onboardingScanning;

  /// No description provided for @onboardingNoDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No TrueNAS discovered automatically. You can enter its IP or hostname directly.'**
  String get onboardingNoDevicesFound;

  /// No description provided for @onboardingDiscoveredServers.
  ///
  /// In en, this message translates to:
  /// **'Discovered on Local Network'**
  String get onboardingDiscoveredServers;

  /// No description provided for @onboardingManualEntry.
  ///
  /// In en, this message translates to:
  /// **'Connect Manually'**
  String get onboardingManualEntry;

  /// No description provided for @onboardingHostLabel.
  ///
  /// In en, this message translates to:
  /// **'LAN IP or Hostname'**
  String get onboardingHostLabel;

  /// No description provided for @onboardingHostHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 192.168.1.50 or truenas.local'**
  String get onboardingHostHint;

  /// No description provided for @onboardingRemoteHostLabel.
  ///
  /// In en, this message translates to:
  /// **'Remote Address (Optional — VPN IP / Domain / DDNS)'**
  String get onboardingRemoteHostLabel;

  /// No description provided for @onboardingRemoteHostHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 100.x.x.x or nas.example.com:8443'**
  String get onboardingRemoteHostHint;

  /// No description provided for @onboardingUseHttps.
  ///
  /// In en, this message translates to:
  /// **'Use encrypted HTTPS / WSS (recommended)'**
  String get onboardingUseHttps;

  /// No description provided for @onboardingAuthModePassword.
  ///
  /// In en, this message translates to:
  /// **'Password Login'**
  String get onboardingAuthModePassword;

  /// No description provided for @onboardingAuthModeApiKey.
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get onboardingAuthModeApiKey;

  /// No description provided for @onboardingUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Admin Username'**
  String get onboardingUsernameLabel;

  /// No description provided for @onboardingPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get onboardingPasswordLabel;

  /// No description provided for @onboardingApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS API Key'**
  String get onboardingApiKeyLabel;

  /// No description provided for @onboardingApiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'1-xxxxxxxxxxxxxxxx...'**
  String get onboardingApiKeyHint;

  /// No description provided for @onboardingPasswordNote.
  ///
  /// In en, this message translates to:
  /// **'Your password is used once to mint a dedicated API key for this device and is never stored.'**
  String get onboardingPasswordNote;

  /// No description provided for @onboardingConnectButton.
  ///
  /// In en, this message translates to:
  /// **'Connect to NAS'**
  String get onboardingConnectButton;

  /// No description provided for @onboardingTryDemoButton.
  ///
  /// In en, this message translates to:
  /// **'Try Built-in Demo NAS'**
  String get onboardingTryDemoButton;

  /// No description provided for @onboardingDemoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Explore PoolDeck instantly against a local simulated TrueNAS 25.10 server — zero risk.'**
  String get onboardingDemoSubtitle;

  /// No description provided for @tofuTitle.
  ///
  /// In en, this message translates to:
  /// **'Trust This NAS Certificate?'**
  String get tofuTitle;

  /// No description provided for @tofuMismatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Warning: NAS Certificate Changed!'**
  String get tofuMismatchTitle;

  /// No description provided for @tofuBody.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS uses a self-signed certificate by default. Confirm that this server belongs to your network before saving its fingerprint.'**
  String get tofuBody;

  /// No description provided for @tofuMismatchBody.
  ///
  /// In en, this message translates to:
  /// **'The certificate fingerprint for {host} no longer matches what you trusted earlier. Only continue if you intentionally renewed or reinstalled TrueNAS.'**
  String tofuMismatchBody(String host);

  /// No description provided for @tofuFingerprintLabel.
  ///
  /// In en, this message translates to:
  /// **'SHA-256 Fingerprint'**
  String get tofuFingerprintLabel;

  /// No description provided for @tofuHostLabel.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get tofuHostLabel;

  /// No description provided for @tofuTrustAndContinue.
  ///
  /// In en, this message translates to:
  /// **'Trust & Connect'**
  String get tofuTrustAndContinue;

  /// No description provided for @tofuCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get tofuCancel;

  /// No description provided for @connBadgeLan.
  ///
  /// In en, this message translates to:
  /// **'Local LAN'**
  String get connBadgeLan;

  /// No description provided for @connBadgeRemote.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Remote'**
  String get connBadgeRemote;

  /// No description provided for @connBadgeDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo Sandbox'**
  String get connBadgeDemo;

  /// No description provided for @connBadgeOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting...'**
  String get connBadgeOffline;

  /// No description provided for @healthAllGoodTitle.
  ///
  /// In en, this message translates to:
  /// **'Everything Looks Healthy'**
  String get healthAllGoodTitle;

  /// No description provided for @healthAllGoodSubtitle.
  ///
  /// In en, this message translates to:
  /// **'All storage pools and drives are operating normally.'**
  String get healthAllGoodSubtitle;

  /// No description provided for @healthAttentionTitle.
  ///
  /// In en, this message translates to:
  /// **'Needs Your Attention'**
  String get healthAttentionTitle;

  /// No description provided for @healthAttentionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 warning requires review.} other{{count} warnings require review.}}'**
  String healthAttentionSubtitle(int count);

  /// No description provided for @healthCriticalTitle.
  ///
  /// In en, this message translates to:
  /// **'Action Required Immediately'**
  String get healthCriticalTitle;

  /// No description provided for @healthCriticalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'One or more pools or drives have critical issues. Inspect below before unplugging any drive.'**
  String get healthCriticalSubtitle;

  /// No description provided for @dashboardSystemCardTitle.
  ///
  /// In en, this message translates to:
  /// **'System Pulse'**
  String get dashboardSystemCardTitle;

  /// No description provided for @dashboardUptimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get dashboardUptimeLabel;

  /// No description provided for @dashboardMemoryLabel.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get dashboardMemoryLabel;

  /// No description provided for @dashboardVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Version'**
  String get dashboardVersionLabel;

  /// No description provided for @dashboardAdapterLabel.
  ///
  /// In en, this message translates to:
  /// **'Protocol Adapter'**
  String get dashboardAdapterLabel;

  /// No description provided for @dashboardPoolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Storage Pools'**
  String get dashboardPoolsTitle;

  /// No description provided for @dashboardNoPoolsTitle.
  ///
  /// In en, this message translates to:
  /// **'No Storage Pool Yet'**
  String get dashboardNoPoolsTitle;

  /// No description provided for @dashboardNoPoolsBody.
  ///
  /// In en, this message translates to:
  /// **'Your TrueNAS has {count} unused drive(s) ready. Use PoolDeck\'s guided wizard or native TrueNAS to create your first protected storage pool.'**
  String dashboardNoPoolsBody(int count);

  /// No description provided for @dashboardDrivesTitle.
  ///
  /// In en, this message translates to:
  /// **'Drives & Temperatures'**
  String get dashboardDrivesTitle;

  /// No description provided for @dashboardAlertsTitle.
  ///
  /// In en, this message translates to:
  /// **'Health Alerts'**
  String get dashboardAlertsTitle;

  /// No description provided for @dashboardNoAlerts.
  ///
  /// In en, this message translates to:
  /// **'No active alerts. Your NAS is quiet and happy.'**
  String get dashboardNoAlerts;

  /// No description provided for @dashboardUpdateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Update Available'**
  String get dashboardUpdateAvailableTitle;

  /// No description provided for @dashboardUpdateAvailableBody.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is ready from official iXsystems servers. PoolDeck never modifies your OS, so official updates stay safe.'**
  String dashboardUpdateAvailableBody(String version);

  /// No description provided for @dashboardPreviewUpdateAction.
  ///
  /// In en, this message translates to:
  /// **'Preview & Update'**
  String get dashboardPreviewUpdateAction;

  /// No description provided for @dashboardRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get dashboardRefresh;

  /// No description provided for @dashboardOpenNativeUi.
  ///
  /// In en, this message translates to:
  /// **'Open Native TrueNAS UI'**
  String get dashboardOpenNativeUi;

  /// No description provided for @dashboardDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Switch / Disconnect NAS'**
  String get dashboardDisconnect;

  /// No description provided for @poolStatusHealthy.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get poolStatusHealthy;

  /// No description provided for @poolStatusDegraded.
  ///
  /// In en, this message translates to:
  /// **'Protected (1+ Drive Issue)'**
  String get poolStatusDegraded;

  /// No description provided for @poolStatusFaulted.
  ///
  /// In en, this message translates to:
  /// **'Offline / Faulted'**
  String get poolStatusFaulted;

  /// No description provided for @poolStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get poolStatusUnknown;

  /// No description provided for @poolUsedOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{used} used of {total}'**
  String poolUsedOfTotal(String used, String total);

  /// No description provided for @poolTermHint.
  ///
  /// In en, this message translates to:
  /// **'Underlying: ZFS Storage Pool'**
  String get poolTermHint;

  /// No description provided for @driveTempUnknown.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get driveTempUnknown;

  /// No description provided for @driveStatusHealthy.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get driveStatusHealthy;

  /// No description provided for @driveStatusHot.
  ///
  /// In en, this message translates to:
  /// **'Warm'**
  String get driveStatusHot;

  /// No description provided for @driveStatusUnused.
  ///
  /// In en, this message translates to:
  /// **'Ready to Use'**
  String get driveStatusUnused;

  /// No description provided for @guardrailManagedLabel.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck Managed'**
  String get guardrailManagedLabel;

  /// No description provided for @guardrailEditableLabel.
  ///
  /// In en, this message translates to:
  /// **'Standard Editable'**
  String get guardrailEditableLabel;

  /// No description provided for @guardrailReadOnlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Protected'**
  String get guardrailReadOnlyLabel;

  /// No description provided for @guardrailReadOnlyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Complex native configuration detected. PoolDeck protects it in read-only mode to avoid overwriting advanced rules.'**
  String get guardrailReadOnlyTooltip;

  /// No description provided for @dryRunTitle.
  ///
  /// In en, this message translates to:
  /// **'Preview Underlying TrueNAS Actions'**
  String get dryRunTitle;

  /// No description provided for @dryRunSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Transparency first: inspect the exact JSON-RPC calls PoolDeck will send before anything changes.'**
  String get dryRunSubtitle;

  /// No description provided for @dryRunStepCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 TrueNAS action} other{{count} TrueNAS actions}}'**
  String dryRunStepCount(int count);

  /// No description provided for @dryRunConfirm.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get dryRunConfirm;

  /// No description provided for @dryRunCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get dryRunCancel;

  /// No description provided for @transparencyToggleLabel.
  ///
  /// In en, this message translates to:
  /// **'Pro Mode'**
  String get transparencyToggleLabel;

  /// No description provided for @transparencyToggleHint.
  ///
  /// In en, this message translates to:
  /// **'Reveal full TrueNAS admin consoles, ZFS/network/automation tools, and technical internals.'**
  String get transparencyToggleHint;

  /// No description provided for @milestoneComingSoonTitle.
  ///
  /// In en, this message translates to:
  /// **'Coming in Next Milestone'**
  String get milestoneComingSoonTitle;

  /// No description provided for @spacesPreviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'M2 delivers the 4-in-1 Shared Space wizard (Dataset + Family Permissions + SMB + 1-Click Desktop Mount) and Read-Only Guardrails.'**
  String get spacesPreviewSubtitle;

  /// No description provided for @appsPreviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'M4 delivers 1-click Tailscale remote networking and audited Immich / Jellyfin / FileBrowser orchestration.'**
  String get appsPreviewSubtitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security & Connection'**
  String get settingsSecurity;

  /// No description provided for @settingsBiometricLock.
  ///
  /// In en, this message translates to:
  /// **'Biometric App Lock'**
  String get settingsBiometricLock;

  /// No description provided for @settingsSavedServers.
  ///
  /// In en, this message translates to:
  /// **'Saved NAS Profiles'**
  String get settingsSavedServers;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About PoolDeck'**
  String get settingsAbout;

  /// No description provided for @settingsAboutBody.
  ///
  /// In en, this message translates to:
  /// **'Apache-2.0 open-source local-first client for TrueNAS 25.04+. Zero cloud lock-in.'**
  String get settingsAboutBody;

  /// No description provided for @alertDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get alertDismiss;

  /// No description provided for @actionOpenNative.
  ///
  /// In en, this message translates to:
  /// **'Open in Native WebUI'**
  String get actionOpenNative;

  /// No description provided for @errorConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not reach TrueNAS: {details}'**
  String errorConnectionFailed(String details);

  /// No description provided for @errorUnsupportedVersion.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS {version} is older than 25.04. PoolDeck requires TrueNAS 25.04+ (JSON-RPC 2.0 WebSocket API).'**
  String errorUnsupportedVersion(String version);

  /// No description provided for @errorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Login failed. Check your username/password or API key.'**
  String get errorInvalidCredentials;

  /// No description provided for @poolCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create Storage Pool'**
  String get poolCreateAction;

  /// No description provided for @poolWizardTitle.
  ///
  /// In en, this message translates to:
  /// **'Guided Storage Pool Wizard'**
  String get poolWizardTitle;

  /// No description provided for @poolWizardNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Pool Name'**
  String get poolWizardNameLabel;

  /// No description provided for @poolWizardNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. tank or family-data'**
  String get poolWizardNameHint;

  /// No description provided for @poolWizardSelectDrives.
  ///
  /// In en, this message translates to:
  /// **'Select Unused Drives'**
  String get poolWizardSelectDrives;

  /// No description provided for @poolWizardProtectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Protection Level'**
  String get poolWizardProtectionTitle;

  /// No description provided for @poolProfileMirrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-Way Mirror (1+ drive fault tolerance)'**
  String get poolProfileMirrorTitle;

  /// No description provided for @poolProfileMirrorDesc.
  ///
  /// In en, this message translates to:
  /// **'Best for 2 drives. Easy to expand later; half capacity used for safety.'**
  String get poolProfileMirrorDesc;

  /// No description provided for @poolProfileRaidz1Title.
  ///
  /// In en, this message translates to:
  /// **'Balanced Protection (1 drive can fail)'**
  String get poolProfileRaidz1Title;

  /// No description provided for @poolProfileRaidz1Desc.
  ///
  /// In en, this message translates to:
  /// **'Best for 3–5 drives. Great balance of usable space and safety.'**
  String get poolProfileRaidz1Desc;

  /// No description provided for @poolProfileRaidz2Title.
  ///
  /// In en, this message translates to:
  /// **'Double Protection (2 drives can fail)'**
  String get poolProfileRaidz2Title;

  /// No description provided for @poolProfileRaidz2Desc.
  ///
  /// In en, this message translates to:
  /// **'Recommended for 4+ large drives. Survives two simultaneous failures.'**
  String get poolProfileRaidz2Desc;

  /// No description provided for @poolProfileStripeTitle.
  ///
  /// In en, this message translates to:
  /// **'Zero Redundancy (Danger: Stripe)'**
  String get poolProfileStripeTitle;

  /// No description provided for @poolProfileStripeDesc.
  ///
  /// In en, this message translates to:
  /// **'Maximum capacity with NO protection. Losing any drive loses all data.'**
  String get poolProfileStripeDesc;

  /// No description provided for @poolShowDangerOptions.
  ///
  /// In en, this message translates to:
  /// **'Show advanced risky layouts (No Redundancy)'**
  String get poolShowDangerOptions;

  /// No description provided for @poolMixedDriveWarning.
  ///
  /// In en, this message translates to:
  /// **'Mixed drive sizes detected: {wasted} cannot be used because ZFS matches the smallest drive ({smallest}).'**
  String poolMixedDriveWarning(String wasted, String smallest);

  /// No description provided for @poolUsableCapacity.
  ///
  /// In en, this message translates to:
  /// **'Usable Space: {usable}'**
  String poolUsableCapacity(String usable);

  /// No description provided for @poolRedundancyCapacity.
  ///
  /// In en, this message translates to:
  /// **'Protection Overhead: {overhead}'**
  String poolRedundancyCapacity(String overhead);

  /// No description provided for @poolPreviewAndCreate.
  ///
  /// In en, this message translates to:
  /// **'Preview & Create Pool'**
  String get poolPreviewAndCreate;

  /// No description provided for @spaceCreateAction.
  ///
  /// In en, this message translates to:
  /// **'New Shared Space'**
  String get spaceCreateAction;

  /// No description provided for @spaceWizardTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Shared Space (4-in-1)'**
  String get spaceWizardTitle;

  /// No description provided for @spacePoolLabel.
  ///
  /// In en, this message translates to:
  /// **'Storage Pool'**
  String get spacePoolLabel;

  /// No description provided for @spaceNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder / Share Name'**
  String get spaceNameLabel;

  /// No description provided for @spaceNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. FamilyPhotos or Movies'**
  String get spaceNameHint;

  /// No description provided for @spaceDescLabel.
  ///
  /// In en, this message translates to:
  /// **'Short Note (Optional)'**
  String get spaceDescLabel;

  /// No description provided for @spaceDailySnapshotsToggle.
  ///
  /// In en, this message translates to:
  /// **'Enable Daily Time-Machine Snapshots'**
  String get spaceDailySnapshotsToggle;

  /// No description provided for @spaceDailySnapshotsHint.
  ///
  /// In en, this message translates to:
  /// **'Automatically keep 14 days of snapshots to undo accidental deletions.'**
  String get spaceDailySnapshotsHint;

  /// No description provided for @spacePreviewAndCreate.
  ///
  /// In en, this message translates to:
  /// **'Preview & Create Space'**
  String get spacePreviewAndCreate;

  /// No description provided for @familyMembersTitle.
  ///
  /// In en, this message translates to:
  /// **'Family Permissions'**
  String get familyMembersTitle;

  /// No description provided for @familyAddMemberAction.
  ///
  /// In en, this message translates to:
  /// **'Add Family Member'**
  String get familyAddMemberAction;

  /// No description provided for @familyAddMemberTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Family SMB Account'**
  String get familyAddMemberTitle;

  /// No description provided for @familyUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Login Username'**
  String get familyUsernameLabel;

  /// No description provided for @familyFullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display Name'**
  String get familyFullNameLabel;

  /// No description provided for @familyPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get familyPasswordLabel;

  /// No description provided for @familyNoMembersHint.
  ///
  /// In en, this message translates to:
  /// **'No family members added yet. Add a member to grant folder access.'**
  String get familyNoMembersHint;

  /// No description provided for @accessHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get accessHidden;

  /// No description provided for @accessReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read Only'**
  String get accessReadOnly;

  /// No description provided for @accessReadWrite.
  ///
  /// In en, this message translates to:
  /// **'Read & Write'**
  String get accessReadWrite;

  /// No description provided for @spaceSavePermissions.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save Permissions'**
  String get spaceSavePermissions;

  /// No description provided for @familyCardAction.
  ///
  /// In en, this message translates to:
  /// **'Family Connection Card'**
  String get familyCardAction;

  /// No description provided for @familyCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Share With Family'**
  String get familyCardTitle;

  /// No description provided for @familyCardCopyAction.
  ///
  /// In en, this message translates to:
  /// **'Copy Instructions'**
  String get familyCardCopyAction;

  /// No description provided for @familyCardCopied.
  ///
  /// In en, this message translates to:
  /// **'Connection instructions copied to clipboard'**
  String get familyCardCopied;

  /// No description provided for @mountSmbAction.
  ///
  /// In en, this message translates to:
  /// **'Mount SMB Drive'**
  String get mountSmbAction;

  /// No description provided for @editPermissionsAction.
  ///
  /// In en, this message translates to:
  /// **'Edit Permissions'**
  String get editPermissionsAction;

  /// No description provided for @timeMachineAction.
  ///
  /// In en, this message translates to:
  /// **'Time Machine'**
  String get timeMachineAction;

  /// No description provided for @timeMachineTitle.
  ///
  /// In en, this message translates to:
  /// **'Time Machine — {space}'**
  String timeMachineTitle(String space);

  /// No description provided for @timeMachinePolicyTitle.
  ///
  /// In en, this message translates to:
  /// **'Automatic Protection Schedule'**
  String get timeMachinePolicyTitle;

  /// No description provided for @timeMachinePresetOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get timeMachinePresetOff;

  /// No description provided for @timeMachinePresetLight.
  ///
  /// In en, this message translates to:
  /// **'7-Day Daily'**
  String get timeMachinePresetLight;

  /// No description provided for @timeMachinePresetDaily14.
  ///
  /// In en, this message translates to:
  /// **'14-Day Family'**
  String get timeMachinePresetDaily14;

  /// No description provided for @timeMachinePresetHourly.
  ///
  /// In en, this message translates to:
  /// **'Hourly + 30d'**
  String get timeMachinePresetHourly;

  /// No description provided for @timeMachinePresetCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom (TrueNAS WebUI)'**
  String get timeMachinePresetCustom;

  /// No description provided for @timeMachineTakeNowAction.
  ///
  /// In en, this message translates to:
  /// **'Take Snapshot Now'**
  String get timeMachineTakeNowAction;

  /// No description provided for @timeMachineLabelHint.
  ///
  /// In en, this message translates to:
  /// **'Optional note (e.g. before-cleanup)'**
  String get timeMachineLabelHint;

  /// No description provided for @timeMachineSnapshotsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recovery Points ({count})'**
  String timeMachineSnapshotsTitle(int count);

  /// No description provided for @timeMachineNoSnapshots.
  ///
  /// In en, this message translates to:
  /// **'No snapshots yet. Take an instant snapshot or enable an automatic schedule above.'**
  String get timeMachineNoSnapshots;

  /// No description provided for @timeMachineSafeCloneAction.
  ///
  /// In en, this message translates to:
  /// **'Safe Clone Recovery'**
  String get timeMachineSafeCloneAction;

  /// No description provided for @timeMachineSafeCloneSuccess.
  ///
  /// In en, this message translates to:
  /// **'Cloned to isolated folder \"{dataset}\". Browse and copy back files safely.'**
  String timeMachineSafeCloneSuccess(String dataset);

  /// No description provided for @timeMachineRollbackAction.
  ///
  /// In en, this message translates to:
  /// **'Rollback (Danger)'**
  String get timeMachineRollbackAction;

  /// No description provided for @timeMachineRollbackSuccess.
  ///
  /// In en, this message translates to:
  /// **'Rolled back \"{dataset}\" to selected snapshot.'**
  String timeMachineRollbackSuccess(String dataset);

  /// No description provided for @timeMachineShareRecoveryToggle.
  ///
  /// In en, this message translates to:
  /// **'Also share cloned recovery folder over SMB'**
  String get timeMachineShareRecoveryToggle;

  /// No description provided for @faultyDriveBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Drive Attention Needed in \"{pool}\"'**
  String faultyDriveBannerTitle(String pool);

  /// No description provided for @faultyDriveBannerBody.
  ///
  /// In en, this message translates to:
  /// **'Drive {disk} (S/N …{serial}) is {status}. Redundancy is degraded; replace soon to restore full protection.'**
  String faultyDriveBannerBody(String disk, String serial, String status);

  /// No description provided for @faultyDriveReplaceAction.
  ///
  /// In en, this message translates to:
  /// **'Guided Drive Replacement'**
  String get faultyDriveReplaceAction;

  /// No description provided for @replaceWizardTitle.
  ///
  /// In en, this message translates to:
  /// **'Guided Drive Replacement (4 Steps)'**
  String get replaceWizardTitle;

  /// No description provided for @replaceStep1Title.
  ///
  /// In en, this message translates to:
  /// **'1. Identify the Exact Faulty Drive'**
  String get replaceStep1Title;

  /// No description provided for @replaceStep1Body.
  ///
  /// In en, this message translates to:
  /// **'Before pulling any drive, check the barcode sticker on the tray and verify the last 6 digits of its Serial Number match below:'**
  String get replaceStep1Body;

  /// No description provided for @replaceSerialLast6Label.
  ///
  /// In en, this message translates to:
  /// **'Serial Number (Last 6)'**
  String get replaceSerialLast6Label;

  /// No description provided for @replaceStep2Title.
  ///
  /// In en, this message translates to:
  /// **'2. Safely Offline & Physical Swap'**
  String get replaceStep2Title;

  /// No description provided for @replaceAlreadyOfflineHint.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS already marks this drive as {status} — no software offline step needed. Once the new drive is connected, continue to Step 3.'**
  String replaceAlreadyOfflineHint(String status);

  /// No description provided for @replaceOfflineNowAction.
  ///
  /// In en, this message translates to:
  /// **'Safely Offline Drive First'**
  String get replaceOfflineNowAction;

  /// No description provided for @replaceStep3Title.
  ///
  /// In en, this message translates to:
  /// **'3. Choose a Replacement Drive'**
  String get replaceStep3Title;

  /// No description provided for @replaceMinSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Minimum required capacity: {minSize}'**
  String replaceMinSizeHint(String minSize);

  /// No description provided for @replaceNoEligibleDrives.
  ///
  /// In en, this message translates to:
  /// **'No unused drives meet the minimum size ({minSize}). Connect a spare drive and tap Refresh.'**
  String replaceNoEligibleDrives(String minSize);

  /// No description provided for @replaceEligibleBadge.
  ///
  /// In en, this message translates to:
  /// **'Compatible'**
  String get replaceEligibleBadge;

  /// No description provided for @replaceIneligibleBadge.
  ///
  /// In en, this message translates to:
  /// **'Too Small'**
  String get replaceIneligibleBadge;

  /// No description provided for @replaceStep4Title.
  ///
  /// In en, this message translates to:
  /// **'4. Preview & Rebuild Data (Resilver)'**
  String get replaceStep4Title;

  /// No description provided for @replaceStartAction.
  ///
  /// In en, this message translates to:
  /// **'Preview & Start Rebuild'**
  String get replaceStartAction;

  /// No description provided for @replaceSuccessBanner.
  ///
  /// In en, this message translates to:
  /// **'Drive replacement complete! Pool \"{pool}\" is rebuilding or back to healthy.'**
  String replaceSuccessBanner(String pool);

  /// No description provided for @appsPoolUnconfiguredTitle.
  ///
  /// In en, this message translates to:
  /// **'Set Up Docker Apps Engine'**
  String get appsPoolUnconfiguredTitle;

  /// No description provided for @appsPoolUnconfiguredBody.
  ///
  /// In en, this message translates to:
  /// **'Choose which storage pool will host TrueNAS Docker apps (creates a hidden system dataset \"ix-apps\").'**
  String get appsPoolUnconfiguredBody;

  /// No description provided for @appsPoolSelectLabel.
  ///
  /// In en, this message translates to:
  /// **'Apps Storage Pool'**
  String get appsPoolSelectLabel;

  /// No description provided for @appsPoolEnableAction.
  ///
  /// In en, this message translates to:
  /// **'Initialize Apps Engine'**
  String get appsPoolEnableAction;

  /// No description provided for @appsEngineRunningBadge.
  ///
  /// In en, this message translates to:
  /// **'Apps Engine Ready ({pool})'**
  String appsEngineRunningBadge(String pool);

  /// No description provided for @appsRemoteHeroTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Remote Access Anywhere'**
  String get appsRemoteHeroTitle;

  /// No description provided for @appsRemoteHeroSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reach your NAS securely outside home via Tailscale, ZeroTier, WireGuard, or your own domain with automatic LAN/Remote failover.'**
  String get appsRemoteHeroSubtitle;

  /// No description provided for @appsRemoteConfiguredBadge.
  ///
  /// In en, this message translates to:
  /// **'Remote Endpoint: {host}'**
  String appsRemoteConfiguredBadge(String host);

  /// No description provided for @appsRemoteSetupAction.
  ///
  /// In en, this message translates to:
  /// **'Configure Remote Access'**
  String get appsRemoteSetupAction;

  /// No description provided for @appsRemoteManageAction.
  ///
  /// In en, this message translates to:
  /// **'Edit Remote Endpoint'**
  String get appsRemoteManageAction;

  /// No description provided for @appsInstalledSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Installed Apps ({count})'**
  String appsInstalledSectionTitle(int count);

  /// No description provided for @appsInstalledEmpty.
  ///
  /// In en, this message translates to:
  /// **'No Docker apps installed yet. Pick an audited app below to deploy in one click.'**
  String get appsInstalledEmpty;

  /// No description provided for @appsCuratedSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Audited Custom Compose Apps'**
  String get appsCuratedSectionTitle;

  /// No description provided for @appsCuratedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Version-pinned official Docker Compose templates — zero unstable third-party catalogs. Your photos and media stay safely in your ZFS Shared Spaces.'**
  String get appsCuratedSubtitle;

  /// No description provided for @appsInstallAction.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get appsInstallAction;

  /// No description provided for @appsInstalledBadge.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get appsInstalledBadge;

  /// No description provided for @appsStartAction.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get appsStartAction;

  /// No description provided for @appsStopAction.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get appsStopAction;

  /// No description provided for @appsOpenWebUiAction.
  ///
  /// In en, this message translates to:
  /// **'Open App'**
  String get appsOpenWebUiAction;

  /// No description provided for @appsRemoveAction.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get appsRemoveAction;

  /// No description provided for @appsDescTailscale.
  ///
  /// In en, this message translates to:
  /// **'Zero-config encrypted P2P Mesh VPN (zero relay cost) to reach your NAS from anywhere.'**
  String get appsDescTailscale;

  /// No description provided for @appsDescImmich.
  ///
  /// In en, this message translates to:
  /// **'Self-hosted family AI photo & video backup — an open-source Google Photos alternative.'**
  String get appsDescImmich;

  /// No description provided for @appsDescJellyfin.
  ///
  /// In en, this message translates to:
  /// **'Private home theater poster wall & hardware-accelerated streaming for all devices.'**
  String get appsDescJellyfin;

  /// No description provided for @appsDescFilebrowser.
  ///
  /// In en, this message translates to:
  /// **'Lightweight web file explorer to browse, upload, and manage NAS folders in any browser.'**
  String get appsDescFilebrowser;

  /// No description provided for @appWizardTitle.
  ///
  /// In en, this message translates to:
  /// **'Install {appName}'**
  String appWizardTitle(String appName);

  /// No description provided for @appWizardNameLabel.
  ///
  /// In en, this message translates to:
  /// **'App Instance Name (lowercase)'**
  String get appWizardNameLabel;

  /// No description provided for @appWizardFolderLabel.
  ///
  /// In en, this message translates to:
  /// **'Shared Space Folder to Mount'**
  String get appWizardFolderLabel;

  /// No description provided for @appWizardNoSpacesHint.
  ///
  /// In en, this message translates to:
  /// **'Create a Shared Space first so this app has a folder to store or read your files.'**
  String get appWizardNoSpacesHint;

  /// No description provided for @appWizardPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Web Access Port'**
  String get appWizardPortLabel;

  /// No description provided for @appWizardHwTranscodeToggle.
  ///
  /// In en, this message translates to:
  /// **'Enable Intel/AMD Hardware Transcoding (/dev/dri)'**
  String get appWizardHwTranscodeToggle;

  /// No description provided for @appWizardDeployAction.
  ///
  /// In en, this message translates to:
  /// **'Preview Compose & Install'**
  String get appWizardDeployAction;

  /// No description provided for @tailscaleWizardTitle.
  ///
  /// In en, this message translates to:
  /// **'Zero-Relay Remote Access Wizard'**
  String get tailscaleWizardTitle;

  /// No description provided for @tailscaleStep1Title.
  ///
  /// In en, this message translates to:
  /// **'1. Deploy Tailscale on TrueNAS (skip if already installed)'**
  String get tailscaleStep1Title;

  /// No description provided for @tailscaleAuthKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Tailscale Auth Key'**
  String get tailscaleAuthKeyLabel;

  /// No description provided for @tailscaleAuthKeyHint.
  ///
  /// In en, this message translates to:
  /// **'tskey-auth-... (Tailscale Admin Console -> Settings -> Keys)'**
  String get tailscaleAuthKeyHint;

  /// No description provided for @tailscaleHostnameLabel.
  ///
  /// In en, this message translates to:
  /// **'NAS Hostname in Tailnet'**
  String get tailscaleHostnameLabel;

  /// No description provided for @tailscaleExitNodeToggle.
  ///
  /// In en, this message translates to:
  /// **'Advertise as Exit Node (route travel traffic via home)'**
  String get tailscaleExitNodeToggle;

  /// No description provided for @tailscaleDeployBtn.
  ///
  /// In en, this message translates to:
  /// **'Preview & Deploy Tailscale'**
  String get tailscaleDeployBtn;

  /// No description provided for @tailscaleStep2Title.
  ///
  /// In en, this message translates to:
  /// **'2. Bind Tailscale Address to PoolDeck'**
  String get tailscaleStep2Title;

  /// No description provided for @tailscaleRemoteHostLabel.
  ///
  /// In en, this message translates to:
  /// **'Tailscale MagicDNS or 100.x IP'**
  String get tailscaleRemoteHostLabel;

  /// No description provided for @tailscaleRemoteHostHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. truenas.tail1234.ts.net or 100.88.42.10'**
  String get tailscaleRemoteHostHint;

  /// No description provided for @tailscaleSaveRemoteBtn.
  ///
  /// In en, this message translates to:
  /// **'Save Remote Endpoint'**
  String get tailscaleSaveRemoteBtn;

  /// No description provided for @tailscaleSavedNotice.
  ///
  /// In en, this message translates to:
  /// **'Remote endpoint saved! PoolDeck will automatically switch to {host} when outside home Wi-Fi.'**
  String tailscaleSavedNotice(String host);

  /// No description provided for @loginAccessModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Access Mode'**
  String get loginAccessModeTitle;

  /// No description provided for @loginModeReadOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Inspection (Zero Writes)'**
  String get loginModeReadOnlyTitle;

  /// No description provided for @loginModeReadOnlyDesc.
  ///
  /// In en, this message translates to:
  /// **'Recommended for TrueNAS veterans: blocks every write API at transport level and skips creating an API key.'**
  String get loginModeReadOnlyDesc;

  /// No description provided for @loginModeFullAdminTitle.
  ///
  /// In en, this message translates to:
  /// **'Full Management'**
  String get loginModeFullAdminTitle;

  /// No description provided for @loginModeFullAdminDesc.
  ///
  /// In en, this message translates to:
  /// **'Enable pool, space, snapshot, disk swap, and app wizards (every write still shows an action preview confirmation).'**
  String get loginModeFullAdminDesc;

  /// No description provided for @readOnlyBadgeClient.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Safe Mode'**
  String get readOnlyBadgeClient;

  /// No description provided for @readOnlyBadgeServer.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Read-Only Role'**
  String get readOnlyBadgeServer;

  /// No description provided for @readOnlyUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock Admin'**
  String get readOnlyUnlockAction;

  /// No description provided for @readOnlyLockAction.
  ///
  /// In en, this message translates to:
  /// **'Lock Read-Only'**
  String get readOnlyLockAction;

  /// No description provided for @readOnlyUnlockDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to Full Management?'**
  String get readOnlyUnlockDialogTitle;

  /// No description provided for @readOnlyUnlockDialogBody.
  ///
  /// In en, this message translates to:
  /// **'You are currently in Read-Only Inspection Mode. Unlocking enables guided write operations (every write still requires action preview confirmation).'**
  String get readOnlyUnlockDialogBody;

  /// No description provided for @readOnlyBlockedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Disabled in Read-Only Mode'**
  String get readOnlyBlockedTooltip;

  /// No description provided for @navConfigVault.
  ///
  /// In en, this message translates to:
  /// **'Config Vault'**
  String get navConfigVault;

  /// No description provided for @configVaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Config Backup & Audit Vault'**
  String get configVaultTitle;

  /// No description provided for @configVaultBackupCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Config Backup'**
  String get configVaultBackupCardTitle;

  /// No description provided for @configVaultBackupCardBody.
  ///
  /// In en, this message translates to:
  /// **'Downloads the 100% official TrueNAS archive (via core.download + config.save) for disaster recovery without ever touching TrueNAS internal SQLite.'**
  String get configVaultBackupCardBody;

  /// No description provided for @configVaultIncludeSecrets.
  ///
  /// In en, this message translates to:
  /// **'Include password secret seed & pool encryption keys (recommended)'**
  String get configVaultIncludeSecrets;

  /// No description provided for @configVaultDownloadAction.
  ///
  /// In en, this message translates to:
  /// **'Back Up Official Config'**
  String get configVaultDownloadAction;

  /// No description provided for @configVaultBackupsListTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved Official Backups ({count})'**
  String configVaultBackupsListTitle(int count);

  /// No description provided for @configVaultNoBackups.
  ///
  /// In en, this message translates to:
  /// **'No official config backups saved on this device yet. Back up before system upgrades or major changes.'**
  String get configVaultNoBackups;

  /// No description provided for @configVaultAuditTitle.
  ///
  /// In en, this message translates to:
  /// **'Declarative Config Audit & Diff'**
  String get configVaultAuditTitle;

  /// No description provided for @configVaultCaptureAction.
  ///
  /// In en, this message translates to:
  /// **'Capture Audit Snapshot'**
  String get configVaultCaptureAction;

  /// No description provided for @configVaultTabTimeline.
  ///
  /// In en, this message translates to:
  /// **'Timeline Diff'**
  String get configVaultTabTimeline;

  /// No description provided for @configVaultTabBaseline.
  ///
  /// In en, this message translates to:
  /// **'Safety Baseline'**
  String get configVaultTabBaseline;

  /// No description provided for @configVaultNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No configuration changes detected since the previous audit snapshot.'**
  String get configVaultNoChanges;

  /// No description provided for @configVaultNeedSnapshotHint.
  ///
  /// In en, this message translates to:
  /// **'Capture at least 1 audit snapshot to track TrueNAS configuration changes over time.'**
  String get configVaultNeedSnapshotHint;

  /// No description provided for @configVaultNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Local Plain-Language Notes ({count})'**
  String configVaultNotesTitle(int count);

  /// No description provided for @configVaultAddNoteAction.
  ///
  /// In en, this message translates to:
  /// **'Add / Edit Note'**
  String get configVaultAddNoteAction;

  /// No description provided for @configVaultNoteHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Family media library for living room TV — do not delete'**
  String get configVaultNoteHint;

  /// No description provided for @configVaultFixSafelyAction.
  ///
  /// In en, this message translates to:
  /// **'Open Guided View'**
  String get configVaultFixSafelyAction;

  /// No description provided for @navCloudServices.
  ///
  /// In en, this message translates to:
  /// **'App Center'**
  String get navCloudServices;

  /// No description provided for @catAllInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get catAllInstalled;

  /// No description provided for @catRemoteAccess.
  ///
  /// In en, this message translates to:
  /// **'Remote Home'**
  String get catRemoteAccess;

  /// No description provided for @catPhotoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Family Photos'**
  String get catPhotoLibrary;

  /// No description provided for @catMediaCenter.
  ///
  /// In en, this message translates to:
  /// **'Media & Downloads'**
  String get catMediaCenter;

  /// No description provided for @catPeerBackup.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Friend Backup'**
  String get catPeerBackup;

  /// No description provided for @catWebFiles.
  ///
  /// In en, this message translates to:
  /// **'Files & Cloud'**
  String get catWebFiles;

  /// No description provided for @appsDetectedExistingBadge.
  ///
  /// In en, this message translates to:
  /// **'Detected Existing ({source})'**
  String appsDetectedExistingBadge(String source);

  /// No description provided for @appsDescZerotier.
  ///
  /// In en, this message translates to:
  /// **'Flexible virtual LAN VPN supporting self-hosted Moon relays for complex home networks.'**
  String get appsDescZerotier;

  /// No description provided for @appsDescPhotoprism.
  ///
  /// In en, this message translates to:
  /// **'AI photo gallery designed to index your existing organized folders read-only without moving files.'**
  String get appsDescPhotoprism;

  /// No description provided for @appsDescSyncthing.
  ///
  /// In en, this message translates to:
  /// **'Zero-cost off-site 3-2-1 backup with a friend\'s NAS — client-side content encryption & filename obfuscation.'**
  String get appsDescSyncthing;

  /// No description provided for @appWizardZeroTierNetLabel.
  ///
  /// In en, this message translates to:
  /// **'ZeroTier 16-char Network ID'**
  String get appWizardZeroTierNetLabel;

  /// No description provided for @appWizardClientCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Official Client App Info'**
  String get appWizardClientCardTitle;

  /// No description provided for @syncthingPairAction.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Friend Pairing'**
  String get syncthingPairAction;

  /// No description provided for @syncthingDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Friend Off-Site Vault (Syncthing)'**
  String get syncthingDialogTitle;

  /// No description provided for @syncthingMyDeviceIdLabel.
  ///
  /// In en, this message translates to:
  /// **'This NAS Device ID (share with friend)'**
  String get syncthingMyDeviceIdLabel;

  /// No description provided for @syncthingApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Syncthing REST API Key'**
  String get syncthingApiKeyLabel;

  /// No description provided for @syncthingConnectBtn.
  ///
  /// In en, this message translates to:
  /// **'Connect to Syncthing'**
  String get syncthingConnectBtn;

  /// No description provided for @syncthingRoleSender.
  ///
  /// In en, this message translates to:
  /// **'Encrypt & send my folder to friend\'s NAS'**
  String get syncthingRoleSender;

  /// No description provided for @syncthingRoleReceiver.
  ///
  /// In en, this message translates to:
  /// **'Host encrypted vault for friend (Receive Encrypted)'**
  String get syncthingRoleReceiver;

  /// No description provided for @syncthingPeerIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Friend\'s Syncthing Device ID'**
  String get syncthingPeerIdLabel;

  /// No description provided for @syncthingPeerNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Friend Nickname'**
  String get syncthingPeerNameLabel;

  /// No description provided for @syncthingFolderLabel.
  ///
  /// In en, this message translates to:
  /// **'Backup Vault Folder Name'**
  String get syncthingFolderLabel;

  /// No description provided for @syncthingPassphraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Encryption Passphrase (encrypts contents & obfuscates filenames)'**
  String get syncthingPassphraseLabel;

  /// No description provided for @syncthingGenPassBtn.
  ///
  /// In en, this message translates to:
  /// **'Generate Strong Key'**
  String get syncthingGenPassBtn;

  /// No description provided for @syncthingPairSubmitBtn.
  ///
  /// In en, this message translates to:
  /// **'Preview & Pair Encrypted Vault'**
  String get syncthingPairSubmitBtn;

  /// No description provided for @syncthingPairSuccess.
  ///
  /// In en, this message translates to:
  /// **'Encrypted peer vault configured! Your friend only stores obfuscated ciphertext blocks.'**
  String get syncthingPairSuccess;

  /// No description provided for @otpDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-Factor Authentication (2FA)'**
  String get otpDialogTitle;

  /// No description provided for @otpDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app for \"{username}\" to finish signing in.'**
  String otpDialogBody(String username);

  /// No description provided for @otpCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'6-Digit Authenticator Code'**
  String get otpCodeLabel;

  /// No description provided for @otpSubmitAction.
  ///
  /// In en, this message translates to:
  /// **'Verify & Sign In'**
  String get otpSubmitAction;

  /// No description provided for @otpUseApiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Tip: You can also sign in directly with a TrueNAS API Key (Settings > My API Keys) to skip interactive 2FA.'**
  String get otpUseApiKeyHint;

  /// No description provided for @configVaultServerRoDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Disabled for TrueNAS Read-Only Role: TrueNAS restricts config.save archive exports to Full Admin accounts because backups can include encryption keys. Declarative audit snapshots and local notes remain fully available below.'**
  String get configVaultServerRoDisabledHint;

  /// No description provided for @opsStripTitle.
  ///
  /// In en, this message translates to:
  /// **'System Protection & Virtualization'**
  String get opsStripTitle;

  /// No description provided for @opsUpsConfigured.
  ///
  /// In en, this message translates to:
  /// **'UPS Protected ({mode})'**
  String opsUpsConfigured(String mode);

  /// No description provided for @opsReplicationStatus.
  ///
  /// In en, this message translates to:
  /// **'Replication: {count} task(s)'**
  String opsReplicationStatus(int count);

  /// No description provided for @opsCloudSyncStatus.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync: {count} task(s)'**
  String opsCloudSyncStatus(int count);

  /// No description provided for @opsVmsSummary.
  ///
  /// In en, this message translates to:
  /// **'VMs: {running}/{total} running'**
  String opsVmsSummary(int running, int total);

  /// No description provided for @opsVmErrorAlert.
  ///
  /// In en, this message translates to:
  /// **'{count} VM Error — Open WebUI'**
  String opsVmErrorAlert(int count);

  /// No description provided for @storageZvolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Block Storage Volumes (ZVOLs for VMs / iSCSI)'**
  String get storageZvolsTitle;

  /// No description provided for @storageScrubScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scrub: {schedule}'**
  String storageScrubScheduled(String schedule);

  /// No description provided for @storageAutoTrimBadge.
  ///
  /// In en, this message translates to:
  /// **'Auto-TRIM ON'**
  String get storageAutoTrimBadge;

  /// No description provided for @spacesViewSharedFirst.
  ///
  /// In en, this message translates to:
  /// **'Shared Spaces'**
  String get spacesViewSharedFirst;

  /// No description provided for @spacesViewAllTree.
  ///
  /// In en, this message translates to:
  /// **'All Datasets'**
  String get spacesViewAllTree;

  /// No description provided for @spacesHiddenShareBadge.
  ///
  /// In en, this message translates to:
  /// **'Hidden Share'**
  String get spacesHiddenShareBadge;

  /// No description provided for @spacesSubpathShareBadge.
  ///
  /// In en, this message translates to:
  /// **'Subfolder Share'**
  String get spacesSubpathShareBadge;

  /// No description provided for @tmInheritedBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Protected by Recursive Pool Snapshot Schedule'**
  String get tmInheritedBannerTitle;

  /// No description provided for @tmInheritedBannerBody.
  ///
  /// In en, this message translates to:
  /// **'Covered by {count} inherited parent/pool task(s): {summary}'**
  String tmInheritedBannerBody(int count, String summary);

  /// No description provided for @catOpsAndSecurity.
  ///
  /// In en, this message translates to:
  /// **'Ops & Proxy'**
  String get catOpsAndSecurity;

  /// No description provided for @appBindCustomUrlAction.
  ///
  /// In en, this message translates to:
  /// **'Bind Custom URL'**
  String get appBindCustomUrlAction;

  /// No description provided for @appCustomUrlDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom Web URL for {appName}'**
  String appCustomUrlDialogTitle(String appName);

  /// No description provided for @appCustomUrlInputHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. https://photos.home.arpa or http://192.168.1.50:2283 (leave blank to clear)'**
  String get appCustomUrlInputHint;

  /// No description provided for @appCustomUrlSavedNotice.
  ///
  /// In en, this message translates to:
  /// **'Saved local access URL for {appName} (stored locally in PoolDeck, zero NAS writes).'**
  String appCustomUrlSavedNotice(String appName);

  /// No description provided for @appUpdateAvailableBadge.
  ///
  /// In en, this message translates to:
  /// **'Image Update Available'**
  String get appUpdateAvailableBadge;

  /// No description provided for @sidebarCollapseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Collapse Sidebar'**
  String get sidebarCollapseTooltip;

  /// No description provided for @sidebarExpandTooltip.
  ///
  /// In en, this message translates to:
  /// **'Expand Sidebar'**
  String get sidebarExpandTooltip;

  /// No description provided for @unusedBaysTitle.
  ///
  /// In en, this message translates to:
  /// **'Available Drive Bays ({count})'**
  String unusedBaysTitle(int count);

  /// No description provided for @unusedBaysSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unassigned drives ready for a new storage pool or hot replacement.'**
  String get unusedBaysSubtitle;

  /// No description provided for @poolBaysSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Pool Drive Bays ({count})'**
  String poolBaysSectionLabel(int count);

  /// No description provided for @bayRoleData.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get bayRoleData;

  /// No description provided for @bayRoleCache.
  ///
  /// In en, this message translates to:
  /// **'L2ARC'**
  String get bayRoleCache;

  /// No description provided for @bayRoleLog.
  ///
  /// In en, this message translates to:
  /// **'SLOG'**
  String get bayRoleLog;

  /// No description provided for @bayRoleSpare.
  ///
  /// In en, this message translates to:
  /// **'Spare'**
  String get bayRoleSpare;

  /// No description provided for @bayRoleSpecial.
  ///
  /// In en, this message translates to:
  /// **'Special'**
  String get bayRoleSpecial;

  /// No description provided for @onboardingPillZeroMod.
  ///
  /// In en, this message translates to:
  /// **'Zero OS Changes'**
  String get onboardingPillZeroMod;

  /// No description provided for @onboardingPillLocalFirst.
  ///
  /// In en, this message translates to:
  /// **'100% Local Direct'**
  String get onboardingPillLocalFirst;

  /// No description provided for @onboardingPillReadOnlySafe.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Safe'**
  String get onboardingPillReadOnlySafe;

  /// No description provided for @navSystemOps.
  ///
  /// In en, this message translates to:
  /// **'System Ops'**
  String get navSystemOps;

  /// No description provided for @opsTabNotifications.
  ///
  /// In en, this message translates to:
  /// **'Alerts & Mail'**
  String get opsTabNotifications;

  /// No description provided for @opsTabServices.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get opsTabServices;

  /// No description provided for @opsTabSecurity.
  ///
  /// In en, this message translates to:
  /// **'2FA & Security'**
  String get opsTabSecurity;

  /// No description provided for @opsTabGeneral.
  ///
  /// In en, this message translates to:
  /// **'General & Keys'**
  String get opsTabGeneral;

  /// No description provided for @storageTabPools.
  ///
  /// In en, this message translates to:
  /// **'Pools & Drives'**
  String get storageTabPools;

  /// No description provided for @storageTabProtection.
  ///
  /// In en, this message translates to:
  /// **'Data Protection (3-2-1)'**
  String get storageTabProtection;

  /// No description provided for @spacesTabSmb.
  ///
  /// In en, this message translates to:
  /// **'SMB Shares'**
  String get spacesTabSmb;

  /// No description provided for @spacesTabTree.
  ///
  /// In en, this message translates to:
  /// **'All Datasets'**
  String get spacesTabTree;

  /// No description provided for @spacesTabNfs.
  ///
  /// In en, this message translates to:
  /// **'NFS & Block'**
  String get spacesTabNfs;

  /// No description provided for @spacesTabAccounts.
  ///
  /// In en, this message translates to:
  /// **'Users & Groups'**
  String get spacesTabAccounts;

  /// No description provided for @appsTabVms.
  ///
  /// In en, this message translates to:
  /// **'Virtual Machines'**
  String get appsTabVms;

  /// No description provided for @opsTabNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get opsTabNetwork;

  /// No description provided for @opsTabAutomation.
  ///
  /// In en, this message translates to:
  /// **'Automation & Boot'**
  String get opsTabAutomation;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

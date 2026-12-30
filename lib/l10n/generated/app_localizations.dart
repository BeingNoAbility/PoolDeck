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

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Meet PoolDeck'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your TrueNAS 25.10+ server directly on your network with clear guided workflows and official APIs.'**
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
  /// **'Used once at sign-in to create a dedicated device API key on TrueNAS; the password is not stored.'**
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
  /// **'Explore PoolDeck immediately with a local simulated TrueNAS server — no hardware required.'**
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

  /// No description provided for @poolUsedOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{used} used of {total}'**
  String poolUsedOfTotal(String used, String total);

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
  /// **'Review the exact TrueNAS actions before applying changes.'**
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
  /// **'Open-source local client for TrueNAS under the Apache-2.0 license.'**
  String get settingsAboutBody;

  /// No description provided for @settingsPrivacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get settingsPrivacyPolicy;

  /// No description provided for @settingsPrivacyPolicySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local-first, zero tracking — view full policy'**
  String get settingsPrivacyPolicySubtitle;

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
  /// **'Version History'**
  String get timeMachineAction;

  /// No description provided for @timeMachineTitle.
  ///
  /// In en, this message translates to:
  /// **'File Version History — {space}'**
  String timeMachineTitle(String space);

  /// No description provided for @timeMachinePolicyTitle.
  ///
  /// In en, this message translates to:
  /// **'Automatic Protection Schedule'**
  String get timeMachinePolicyTitle;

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

  /// No description provided for @appsRemoteConfiguredBadge.
  ///
  /// In en, this message translates to:
  /// **'Remote Endpoint: {host}'**
  String appsRemoteConfiguredBadge(String host);

  /// No description provided for @appsRemoteManageAction.
  ///
  /// In en, this message translates to:
  /// **'Edit Remote Endpoint'**
  String get appsRemoteManageAction;

  /// No description provided for @appsInstalledEmpty.
  ///
  /// In en, this message translates to:
  /// **'No Docker apps installed yet. Pick an audited app below to deploy in one click.'**
  String get appsInstalledEmpty;

  /// No description provided for @appsInstallAction.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get appsInstallAction;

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
  /// **'Encrypted peer-to-peer mesh VPN to reach your NAS from anywhere without port forwarding.'**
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

  /// No description provided for @loginModeFullAdminTitle.
  ///
  /// In en, this message translates to:
  /// **'Full Management'**
  String get loginModeFullAdminTitle;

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

  /// No description provided for @navConfigVault.
  ///
  /// In en, this message translates to:
  /// **'Config Vault'**
  String get navConfigVault;

  /// No description provided for @configVaultBackupCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Config Backup'**
  String get configVaultBackupCardTitle;

  /// No description provided for @configVaultBackupCardBody.
  ///
  /// In en, this message translates to:
  /// **'Downloads the official TrueNAS configuration archive via core.download for disaster recovery.'**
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

  /// No description provided for @appsDescSyncthing.
  ///
  /// In en, this message translates to:
  /// **'Off-site 3-2-1 peer backup with client-side content encryption and filename obfuscation.'**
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
  /// **'Saved local access URL for {appName} on this device.'**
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
  /// **'Official API'**
  String get onboardingPillZeroMod;

  /// No description provided for @onboardingPillLocalFirst.
  ///
  /// In en, this message translates to:
  /// **'Local Direct'**
  String get onboardingPillLocalFirst;

  /// No description provided for @onboardingPillReadOnlySafe.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Mode'**
  String get onboardingPillReadOnlySafe;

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

  /// No description provided for @opsPlanSaveSystemOutboundEmailSmtp.
  ///
  /// In en, this message translates to:
  /// **'Save system outbound email (SMTP) settings'**
  String get opsPlanSaveSystemOutboundEmailSmtp;

  /// No description provided for @opsPlanBindAlertRecipientEmailFor.
  ///
  /// In en, this message translates to:
  /// **'Bind alert recipient email for admin \"{p0}\"'**
  String opsPlanBindAlertRecipientEmailFor(Object p0);

  /// No description provided for @opsPlanCreateEnableEmailAlertNotification.
  ///
  /// In en, this message translates to:
  /// **'Create & enable Email alert notification service'**
  String get opsPlanCreateEnableEmailAlertNotification;

  /// No description provided for @opsPlanSaveEmailAlertNotificationSetup.
  ///
  /// In en, this message translates to:
  /// **'Save Email & Alert Notification Setup'**
  String get opsPlanSaveEmailAlertNotificationSetup;

  /// No description provided for @opsPlanUpdatesTruenasOutboundSmtpSettings.
  ///
  /// In en, this message translates to:
  /// **'Updates TrueNAS outbound SMTP settings so disk and pool alerts reach your inbox.'**
  String get opsPlanUpdatesTruenasOutboundSmtpSettings;

  /// No description provided for @opsPlanSendTestEmail.
  ///
  /// In en, this message translates to:
  /// **'Send Test Email'**
  String get opsPlanSendTestEmail;

  /// No description provided for @opsPlanSendsATestEmailUsing.
  ///
  /// In en, this message translates to:
  /// **'Sends a test email using the saved TrueNAS SMTP configuration.'**
  String get opsPlanSendsATestEmailUsing;

  /// No description provided for @opsPlanSendTestMessageViaMail.
  ///
  /// In en, this message translates to:
  /// **'Send test message via mail.send'**
  String get opsPlanSendTestMessageViaMail;

  /// No description provided for @opsPlanCreateAlertService.
  ///
  /// In en, this message translates to:
  /// **'Create Alert Service \"{p0}\"'**
  String opsPlanCreateAlertService(Object p0);

  /// No description provided for @opsPlanUpdateAlertService.
  ///
  /// In en, this message translates to:
  /// **'Update Alert Service \"{p0}\"'**
  String opsPlanUpdateAlertService(Object p0);

  /// No description provided for @opsPlanConfiguresExternalTruenasAlertChannel.
  ///
  /// In en, this message translates to:
  /// **'Configures external TrueNAS alert channel ({p0}, min level {p1}).'**
  String opsPlanConfiguresExternalTruenasAlertChannel(Object p0, Object p1);

  /// No description provided for @opsPlanDeleteAlertService.
  ///
  /// In en, this message translates to:
  /// **'Delete Alert Service \"{p0}\"'**
  String opsPlanDeleteAlertService(Object p0);

  /// No description provided for @opsPlanTruenasWillStopSendingAlert.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS will stop sending alert notifications to this channel.'**
  String get opsPlanTruenasWillStopSendingAlert;

  /// No description provided for @opsPlanTestAlertService.
  ///
  /// In en, this message translates to:
  /// **'Test Alert Service \"{p0}\"'**
  String opsPlanTestAlertService(Object p0);

  /// No description provided for @opsPlanSendsATestAlertTo.
  ///
  /// In en, this message translates to:
  /// **'Sends a test alert to verify delivery through this channel.'**
  String get opsPlanSendsATestAlertTo;

  /// No description provided for @opsPlanTriggerAlertserviceTest.
  ///
  /// In en, this message translates to:
  /// **'Trigger alertservice.test'**
  String get opsPlanTriggerAlertserviceTest;

  /// No description provided for @opsPlanUpdateAlertClassPolicies.
  ///
  /// In en, this message translates to:
  /// **'Update Alert Class Policies'**
  String get opsPlanUpdateAlertClassPolicies;

  /// No description provided for @opsPlanSavesCustomAlertLevelFrequency.
  ///
  /// In en, this message translates to:
  /// **'Saves custom alert level & frequency rules ({p0} rule(s)).'**
  String opsPlanSavesCustomAlertLevelFrequency(Object p0);

  /// No description provided for @opsPlanSaveAlertclassesUpdate.
  ///
  /// In en, this message translates to:
  /// **'Save alertclasses.update'**
  String get opsPlanSaveAlertclassesUpdate;

  /// No description provided for @opsPlanCreateScrubScheduleFor.
  ///
  /// In en, this message translates to:
  /// **'Create Scrub Schedule for \"{p0}\"'**
  String opsPlanCreateScrubScheduleFor(Object p0);

  /// No description provided for @opsPlanUpdateScrubScheduleFor.
  ///
  /// In en, this message translates to:
  /// **'Update Scrub Schedule for \"{p0}\"'**
  String opsPlanUpdateScrubScheduleFor(Object p0);

  /// No description provided for @opsPlanSchedulesPeriodicZfsIntegrityVerificati.
  ///
  /// In en, this message translates to:
  /// **'Schedules periodic ZFS integrity verification (min threshold {p0} days).'**
  String opsPlanSchedulesPeriodicZfsIntegrityVerificati(Object p0);

  /// No description provided for @opsPlanCreatePeriodicScrubTask.
  ///
  /// In en, this message translates to:
  /// **'Create periodic scrub task'**
  String get opsPlanCreatePeriodicScrubTask;

  /// No description provided for @opsPlanUpdatePeriodicScrubTask.
  ///
  /// In en, this message translates to:
  /// **'Update periodic scrub task'**
  String get opsPlanUpdatePeriodicScrubTask;

  /// No description provided for @opsPlanDeleteScrubScheduleFor.
  ///
  /// In en, this message translates to:
  /// **'Delete Scrub Schedule for \"{p0}\"'**
  String opsPlanDeleteScrubScheduleFor(Object p0);

  /// No description provided for @opsPlanRemovesTheAutomaticScrubSchedule.
  ///
  /// In en, this message translates to:
  /// **'Removes the automatic scrub schedule for this pool.'**
  String get opsPlanRemovesTheAutomaticScrubSchedule;

  /// No description provided for @opsPlanDeleteScrubTask.
  ///
  /// In en, this message translates to:
  /// **'Delete scrub task'**
  String get opsPlanDeleteScrubTask;

  /// No description provided for @opsPlanSetsZfsPoolPropertyAutotrim.
  ///
  /// In en, this message translates to:
  /// **'Sets ZFS pool property autotrim={p0} for background SSD block reclamation.'**
  String opsPlanSetsZfsPoolPropertyAutotrim(Object p0);

  /// No description provided for @opsPlanUpdatePoolAutotrimProperty.
  ///
  /// In en, this message translates to:
  /// **'Update pool autotrim property'**
  String get opsPlanUpdatePoolAutotrimProperty;

  /// No description provided for @opsPlanUpdateDrivePowerNotes.
  ///
  /// In en, this message translates to:
  /// **'Update Drive {p0} Power & Notes'**
  String opsPlanUpdateDrivePowerNotes(Object p0);

  /// No description provided for @opsPlanStandbyApm.
  ///
  /// In en, this message translates to:
  /// **'Standby: {p0} • APM: {p1}'**
  String opsPlanStandbyApm(Object p0, Object p1);

  /// No description provided for @opsPlanUpdateDiskAttributes.
  ///
  /// In en, this message translates to:
  /// **'Update disk attributes'**
  String get opsPlanUpdateDiskAttributes;

  /// No description provided for @opsPlanUpdateDatasetProperties.
  ///
  /// In en, this message translates to:
  /// **'Update Dataset \"{p0}\" Properties'**
  String opsPlanUpdateDatasetProperties(Object p0);

  /// No description provided for @opsPlanUpdatesZfsDatasetQuotaCompression.
  ///
  /// In en, this message translates to:
  /// **'Updates ZFS dataset quota, compression, recordsize, or comments online without data loss.'**
  String get opsPlanUpdatesZfsDatasetQuotaCompression;

  /// No description provided for @opsPlanUpdateZfsDatasetProperties.
  ///
  /// In en, this message translates to:
  /// **'Update ZFS dataset properties'**
  String get opsPlanUpdateZfsDatasetProperties;

  /// No description provided for @opsPlanUnlockEncryptedDataset.
  ///
  /// In en, this message translates to:
  /// **'Unlock Encrypted Dataset \"{p0}\"'**
  String opsPlanUnlockEncryptedDataset(Object p0);

  /// No description provided for @opsPlanUnlockMountEncryptedZfsDataset.
  ///
  /// In en, this message translates to:
  /// **'Unlock & mount encrypted ZFS dataset'**
  String get opsPlanUnlockMountEncryptedZfsDataset;

  /// No description provided for @opsPlanLockEncryptedDataset.
  ///
  /// In en, this message translates to:
  /// **'Lock Encrypted Dataset \"{p0}\"'**
  String opsPlanLockEncryptedDataset(Object p0);

  /// No description provided for @opsPlanUnmountsTheDatasetAndUnloads.
  ///
  /// In en, this message translates to:
  /// **'Unmounts the dataset and unloads its ZFS encryption key from RAM. Active shares or apps using it will stop.'**
  String get opsPlanUnmountsTheDatasetAndUnloads;

  /// No description provided for @opsPlanUnmountLockEncryptedDataset.
  ///
  /// In en, this message translates to:
  /// **'Unmount & lock encrypted dataset'**
  String get opsPlanUnmountLockEncryptedDataset;

  /// No description provided for @opsPlanStartsTheDaemonImmediately.
  ///
  /// In en, this message translates to:
  /// **'Starts the {p0} daemon immediately.'**
  String opsPlanStartsTheDaemonImmediately(Object p0);

  /// No description provided for @opsPlanStopsImmediatelyActiveClientsWill.
  ///
  /// In en, this message translates to:
  /// **'Stops {p0} immediately; active clients will disconnect.'**
  String opsPlanStopsImmediatelyActiveClientsWill(Object p0);

  /// No description provided for @opsPlanStartDaemon.
  ///
  /// In en, this message translates to:
  /// **'Start daemon'**
  String get opsPlanStartDaemon;

  /// No description provided for @opsPlanStopDaemon.
  ///
  /// In en, this message translates to:
  /// **'Stop daemon'**
  String get opsPlanStopDaemon;

  /// No description provided for @opsPlanRestartService.
  ///
  /// In en, this message translates to:
  /// **'Restart Service \"{p0}\"'**
  String opsPlanRestartService(Object p0);

  /// No description provided for @opsPlanReloadsConfigurationAndRestarts.
  ///
  /// In en, this message translates to:
  /// **'Reloads configuration and restarts {p0}.'**
  String opsPlanReloadsConfigurationAndRestarts(Object p0);

  /// No description provided for @opsPlanRestartDaemon.
  ///
  /// In en, this message translates to:
  /// **'Restart daemon'**
  String get opsPlanRestartDaemon;

  /// No description provided for @opsPlanSaveUpsPowerProtectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Save UPS Power Protection Settings'**
  String get opsPlanSaveUpsPowerProtectionSettings;

  /// No description provided for @opsPlanConfiguresAutomatedCleanShutdownOn.
  ///
  /// In en, this message translates to:
  /// **'Configures automated clean shutdown on power outage to protect ZFS integrity.'**
  String get opsPlanConfiguresAutomatedCleanShutdownOn;

  /// No description provided for @opsPlanUpdateUpsConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Update UPS configuration'**
  String get opsPlanUpdateUpsConfiguration;

  /// No description provided for @opsPlanEnableUpsServiceAtBoot.
  ///
  /// In en, this message translates to:
  /// **'Enable UPS service at boot'**
  String get opsPlanEnableUpsServiceAtBoot;

  /// No description provided for @opsPlanStartUpsMonitoringService.
  ///
  /// In en, this message translates to:
  /// **'Start UPS monitoring service'**
  String get opsPlanStartUpsMonitoringService;

  /// No description provided for @opsPlanSaveSshSecuritySettings.
  ///
  /// In en, this message translates to:
  /// **'Save SSH Security Settings'**
  String get opsPlanSaveSshSecuritySettings;

  /// No description provided for @opsPlanUpdateSshDaemonSettings.
  ///
  /// In en, this message translates to:
  /// **'Update SSH daemon settings'**
  String get opsPlanUpdateSshDaemonSettings;

  /// No description provided for @opsPlanSaveGlobalSmbSettings.
  ///
  /// In en, this message translates to:
  /// **'Save Global SMB Settings'**
  String get opsPlanSaveGlobalSmbSettings;

  /// No description provided for @opsPlanUpdatesGlobalSmbProtocolOptions.
  ///
  /// In en, this message translates to:
  /// **'Updates global SMB protocol options (workgroup, Apple extensions, multichannel, and protocol floor).'**
  String get opsPlanUpdatesGlobalSmbProtocolOptions;

  /// No description provided for @opsPlanSecurityWarningSmb1HasKnown.
  ///
  /// In en, this message translates to:
  /// **'Security warning: SMB1 has known critical vulnerabilities. Enable only for legacy hardware.'**
  String get opsPlanSecurityWarningSmb1HasKnown;

  /// No description provided for @opsPlanCompatibilityNoticeRequiringSmb3Minimum.
  ///
  /// In en, this message translates to:
  /// **'Compatibility notice: Requiring SMB3 minimum may prevent older media players or embedded devices from connecting.'**
  String get opsPlanCompatibilityNoticeRequiringSmb3Minimum;

  /// No description provided for @opsPlanUpdateSmbGlobalConfig.
  ///
  /// In en, this message translates to:
  /// **'Update SMB global config'**
  String get opsPlanUpdateSmbGlobalConfig;

  /// No description provided for @opsPlanSaveGlobalNfsSettings.
  ///
  /// In en, this message translates to:
  /// **'Save Global NFS Settings'**
  String get opsPlanSaveGlobalNfsSettings;

  /// No description provided for @opsPlanUpdatesNfsProtocolVersionsAnd.
  ///
  /// In en, this message translates to:
  /// **'Updates NFS protocol versions and mount permissions.'**
  String get opsPlanUpdatesNfsProtocolVersionsAnd;

  /// No description provided for @opsPlanUpdateNfsGlobalConfig.
  ///
  /// In en, this message translates to:
  /// **'Update NFS global config'**
  String get opsPlanUpdateNfsGlobalConfig;

  /// No description provided for @opsPlanSaveFtpServiceSettings.
  ///
  /// In en, this message translates to:
  /// **'Save FTP Service Settings'**
  String get opsPlanSaveFtpServiceSettings;

  /// No description provided for @opsPlanUpdatesFtpPortConnectionLimits.
  ///
  /// In en, this message translates to:
  /// **'Updates FTP port, connection limits, and TLS settings.'**
  String get opsPlanUpdatesFtpPortConnectionLimits;

  /// No description provided for @opsPlanUpdateFtpGlobalConfig.
  ///
  /// In en, this message translates to:
  /// **'Update FTP global config'**
  String get opsPlanUpdateFtpGlobalConfig;

  /// No description provided for @opsPlanGenerate2faTotpSecretFor.
  ///
  /// In en, this message translates to:
  /// **'Generate 2FA TOTP Secret for \"{p0}\"'**
  String opsPlanGenerate2faTotpSecretFor(Object p0);

  /// No description provided for @opsPlanGeneratesAFreshTotpSecret.
  ///
  /// In en, this message translates to:
  /// **'Generates a fresh TOTP secret in TrueNAS and displays an offline QR code for your authenticator app.'**
  String get opsPlanGeneratesAFreshTotpSecret;

  /// No description provided for @opsPlanGenerateUser2faTotpSecret.
  ///
  /// In en, this message translates to:
  /// **'Generate user 2FA TOTP secret'**
  String get opsPlanGenerateUser2faTotpSecret;

  /// No description provided for @opsPlanClear2faSecretFor.
  ///
  /// In en, this message translates to:
  /// **'Clear 2FA Secret for \"{p0}\"'**
  String opsPlanClear2faSecretFor(Object p0);

  /// No description provided for @opsPlanRemovesTheTotpSecretAssociated.
  ///
  /// In en, this message translates to:
  /// **'Removes the TOTP secret associated with this user account.'**
  String get opsPlanRemovesTheTotpSecretAssociated;

  /// No description provided for @opsPlanUnsetUser2faSecret.
  ///
  /// In en, this message translates to:
  /// **'Unset user 2FA secret'**
  String get opsPlanUnsetUser2faSecret;

  /// No description provided for @opsPlanEnableGlobalTruenasTwoFactor.
  ///
  /// In en, this message translates to:
  /// **'Enable Global TrueNAS Two-Factor Auth (2FA)'**
  String get opsPlanEnableGlobalTruenasTwoFactor;

  /// No description provided for @opsPlanDisableGlobalTruenasTwoFactor.
  ///
  /// In en, this message translates to:
  /// **'Disable Global TrueNAS Two-Factor Auth (2FA)'**
  String get opsPlanDisableGlobalTruenasTwoFactor;

  /// No description provided for @opsPlanPasswordLoginsWillRequireA.
  ///
  /// In en, this message translates to:
  /// **'Password logins will require a 6-digit TOTP code (API keys continue working).'**
  String get opsPlanPasswordLoginsWillRequireA;

  /// No description provided for @opsPlanPasswordLoginsWillNoLonger.
  ///
  /// In en, this message translates to:
  /// **'Password logins will no longer require a 2FA code.'**
  String get opsPlanPasswordLoginsWillNoLonger;

  /// No description provided for @opsPlanUpdateGlobal2faPolicy.
  ///
  /// In en, this message translates to:
  /// **'Update global 2FA policy'**
  String get opsPlanUpdateGlobal2faPolicy;

  /// No description provided for @opsPlanSaveTruenasSystemGeneralSettings.
  ///
  /// In en, this message translates to:
  /// **'Save TrueNAS System General Settings'**
  String get opsPlanSaveTruenasSystemGeneralSettings;

  /// No description provided for @opsPlanUpdatesSystemTimezoneHttpsRedirect.
  ///
  /// In en, this message translates to:
  /// **'Updates system timezone, HTTPS redirect, or WebUI ports.'**
  String get opsPlanUpdatesSystemTimezoneHttpsRedirect;

  /// No description provided for @opsPlanYouModifiedWebuiPortsRestarting.
  ///
  /// In en, this message translates to:
  /// **'You modified WebUI ports. Restarting the WebUI will require reconnecting on the new port.'**
  String get opsPlanYouModifiedWebuiPortsRestarting;

  /// No description provided for @opsPlanUpdateSystemGeneralConfig.
  ///
  /// In en, this message translates to:
  /// **'Update system general config'**
  String get opsPlanUpdateSystemGeneralConfig;

  /// No description provided for @opsPlanAddNtpServer.
  ///
  /// In en, this message translates to:
  /// **'Add NTP Server \"{p0}\"'**
  String opsPlanAddNtpServer(Object p0);

  /// No description provided for @opsPlanUpdateNtpServer.
  ///
  /// In en, this message translates to:
  /// **'Update NTP Server \"{p0}\"'**
  String opsPlanUpdateNtpServer(Object p0);

  /// No description provided for @opsPlanKeepsTruenasSystemClockAccurate.
  ///
  /// In en, this message translates to:
  /// **'Keeps TrueNAS system clock accurate for 2FA TOTP & TLS certificate validation.'**
  String get opsPlanKeepsTruenasSystemClockAccurate;

  /// No description provided for @opsPlanCreateNtpServer.
  ///
  /// In en, this message translates to:
  /// **'Create NTP server'**
  String get opsPlanCreateNtpServer;

  /// No description provided for @opsPlanDeleteNtpServer.
  ///
  /// In en, this message translates to:
  /// **'Delete NTP Server \"{p0}\"'**
  String opsPlanDeleteNtpServer(Object p0);

  /// No description provided for @opsPlanRemovesThisNtpServerFrom.
  ///
  /// In en, this message translates to:
  /// **'Removes this NTP server from TrueNAS time synchronization.'**
  String get opsPlanRemovesThisNtpServerFrom;

  /// No description provided for @opsPlanCreateApiKey.
  ///
  /// In en, this message translates to:
  /// **'Create API Key \"{p0}\"'**
  String opsPlanCreateApiKey(Object p0);

  /// No description provided for @opsPlanIssuesANewTruenasApi.
  ///
  /// In en, this message translates to:
  /// **'Issues a new TrueNAS API Key for \"{p0}\". The raw secret is shown only once.'**
  String opsPlanIssuesANewTruenasApi(Object p0);

  /// No description provided for @opsPlanIssueTruenasApiKey.
  ///
  /// In en, this message translates to:
  /// **'Issue TrueNAS API Key'**
  String get opsPlanIssueTruenasApiKey;

  /// No description provided for @opsPlanRevokeApiKey.
  ///
  /// In en, this message translates to:
  /// **'Revoke API Key \"{p0}\"'**
  String opsPlanRevokeApiKey(Object p0);

  /// No description provided for @opsPlanImmediatelyRevokesAccessForAny.
  ///
  /// In en, this message translates to:
  /// **'Immediately revokes access for any client or integration using this API key.'**
  String get opsPlanImmediatelyRevokesAccessForAny;

  /// No description provided for @opsPlanRevokeDeleteApiKey.
  ///
  /// In en, this message translates to:
  /// **'Revoke & delete API Key'**
  String get opsPlanRevokeDeleteApiKey;

  /// No description provided for @opsPlanGenerateImportSelfSignedTls.
  ///
  /// In en, this message translates to:
  /// **'Generate & Import Self-Signed TLS Cert \"{p0}\"'**
  String opsPlanGenerateImportSelfSignedTls(Object p0);

  /// No description provided for @opsPlanImportSelfSignedCert.
  ///
  /// In en, this message translates to:
  /// **'Import self-signed cert \"{p0}\"'**
  String opsPlanImportSelfSignedCert(Object p0);

  /// No description provided for @opsPlanActivateForTruenasWebui.
  ///
  /// In en, this message translates to:
  /// **'Activate for TrueNAS WebUI'**
  String get opsPlanActivateForTruenasWebui;

  /// No description provided for @opsPlanSwitchWebuiCertificateTo.
  ///
  /// In en, this message translates to:
  /// **'Switch WebUI Certificate to \"{p0}\"'**
  String opsPlanSwitchWebuiCertificateTo(Object p0);

  /// No description provided for @opsPlanSetsAsTheActiveTruenas.
  ///
  /// In en, this message translates to:
  /// **'Sets \"{p0}\" as the active TrueNAS WebUI HTTPS certificate.'**
  String opsPlanSetsAsTheActiveTruenas(Object p0);

  /// No description provided for @opsPlanUpdateActiveWebuiCertificate.
  ///
  /// In en, this message translates to:
  /// **'Update active WebUI certificate'**
  String get opsPlanUpdateActiveWebuiCertificate;

  /// No description provided for @opsPlanDeleteUnusedTlsCertificate.
  ///
  /// In en, this message translates to:
  /// **'Delete Unused TLS Certificate \"{p0}\"'**
  String opsPlanDeleteUnusedTlsCertificate(Object p0);

  /// No description provided for @opsPlanPermanentlyDeletesUnusedCertificate.
  ///
  /// In en, this message translates to:
  /// **'Permanently deletes unused certificate \"{p0}\".'**
  String opsPlanPermanentlyDeletesUnusedCertificate(Object p0);

  /// No description provided for @opsPlanDeleteCertificate.
  ///
  /// In en, this message translates to:
  /// **'Delete certificate #{p0}'**
  String opsPlanDeleteCertificate(Object p0);

  /// No description provided for @opsPlanUpdateAcmeAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Update ACME Authenticator \"{p0}\"'**
  String opsPlanUpdateAcmeAuthenticator(Object p0);

  /// No description provided for @opsPlanAddAcmeAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Add ACME Authenticator \"{p0}\"'**
  String opsPlanAddAcmeAuthenticator(Object p0);

  /// No description provided for @opsPlanConfiguresDns01AuthenticatorFor.
  ///
  /// In en, this message translates to:
  /// **'Configures DNS-01 authenticator for automated Let\'s Encrypt renewals (tokens redacted).'**
  String get opsPlanConfiguresDns01AuthenticatorFor;

  /// No description provided for @opsPlanUpdateAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Update authenticator #{p0}'**
  String opsPlanUpdateAuthenticator(Object p0);

  /// No description provided for @opsPlanCreateAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Create authenticator \"{p0}\"'**
  String opsPlanCreateAuthenticator(Object p0);

  /// No description provided for @opsPlanDeleteAcmeAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Delete ACME Authenticator \"{p0}\"'**
  String opsPlanDeleteAcmeAuthenticator(Object p0);

  /// No description provided for @opsPlanRemovesDns01Authenticator.
  ///
  /// In en, this message translates to:
  /// **'Removes DNS-01 authenticator \"{p0}\". ACME certificates depending on it will no longer auto-renew.'**
  String opsPlanRemovesDns01Authenticator(String p0);

  /// No description provided for @opsPlanDeleteAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Delete authenticator #{p0}'**
  String opsPlanDeleteAuthenticator(Object p0);

  /// No description provided for @netPlanStageChangesFor.
  ///
  /// In en, this message translates to:
  /// **'Stage Changes for \"{p0}\"'**
  String netPlanStageChangesFor(Object p0);

  /// No description provided for @netPlanStageNewInterface.
  ///
  /// In en, this message translates to:
  /// **'Stage New Interface \"{p0}\"'**
  String netPlanStageNewInterface(Object p0);

  /// No description provided for @netPlanStagesConfigurationChangesSafelyWithout.
  ///
  /// In en, this message translates to:
  /// **'Stages configuration changes safely without dropping the network immediately. Click \"Test Changes (60s Auto-Rollback)\" next to apply safely.'**
  String get netPlanStagesConfigurationChangesSafelyWithout;

  /// No description provided for @netPlanNoticeCarriesYourActivePooldeck.
  ///
  /// In en, this message translates to:
  /// **'Notice: \"{p0}\" carries your active PoolDeck session. When tested, TrueNAS auto-rolls back after 60s if you lose connectivity.'**
  String netPlanNoticeCarriesYourActivePooldeck(Object p0);

  /// No description provided for @netPlanStageUpdateFor.
  ///
  /// In en, this message translates to:
  /// **'Stage update for \"{p0}\"'**
  String netPlanStageUpdateFor(Object p0);

  /// No description provided for @netPlanStageCreate.
  ///
  /// In en, this message translates to:
  /// **'Stage create \"{p0}\"'**
  String netPlanStageCreate(Object p0);

  /// No description provided for @netPlanVmBridgeWizardStaged.
  ///
  /// In en, this message translates to:
  /// **'VM Bridge \"{p0}\" Wizard (Staged)'**
  String netPlanVmBridgeWizardStaged(Object p0);

  /// No description provided for @netPlanMigratesFromOntoNewBridge.
  ///
  /// In en, this message translates to:
  /// **'Migrates {p0} from {p1} onto new bridge {p2} so VMs can reach the TrueNAS host. Staged first for safe 60s test commit.'**
  String netPlanMigratesFromOntoNewBridge(String p0, String p1, String p2);

  /// No description provided for @netPlanAfterStagingClickTestChanges.
  ///
  /// In en, this message translates to:
  /// **'After staging, click \"Test Changes (60s Auto-Rollback)\" and then \"Keep Changes\" once verified.'**
  String get netPlanAfterStagingClickTestChanges;

  /// No description provided for @netPlanClearIpDhcpOn.
  ///
  /// In en, this message translates to:
  /// **'Clear IP/DHCP on {p0}'**
  String netPlanClearIpDhcpOn(Object p0);

  /// No description provided for @netPlanCreateBridgeWithMember.
  ///
  /// In en, this message translates to:
  /// **'Create bridge {p0} ({p1}) with member {p2}'**
  String netPlanCreateBridgeWithMember(Object p0, Object p1, Object p2);

  /// No description provided for @netPlanStageDeleteInterface.
  ///
  /// In en, this message translates to:
  /// **'Stage Delete Interface \"{p0}\"'**
  String netPlanStageDeleteInterface(Object p0);

  /// No description provided for @netPlanStagesRemovalOfInterfaceApplied.
  ///
  /// In en, this message translates to:
  /// **'Stages removal of interface \"{p0}\" (applied after Test Commit).'**
  String netPlanStagesRemovalOfInterfaceApplied(Object p0);

  /// No description provided for @netPlanDeleteInterface.
  ///
  /// In en, this message translates to:
  /// **'Delete interface {p0}'**
  String netPlanDeleteInterface(Object p0);

  /// No description provided for @netPlanTestNetworkChangesSAuto.
  ///
  /// In en, this message translates to:
  /// **'Test Network Changes ({p0}s Auto-Rollback)'**
  String netPlanTestNetworkChangesSAuto(Object p0);

  /// No description provided for @netPlanAppliesStagedInterfaceChangesImmediatel.
  ///
  /// In en, this message translates to:
  /// **'Applies staged interface changes immediately. If connectivity drops, TrueNAS automatically rolls back after {p0}s!'**
  String netPlanAppliesStagedInterfaceChangesImmediatel(Object p0);

  /// No description provided for @netPlanCommitWithSRollbackTimer.
  ///
  /// In en, this message translates to:
  /// **'Commit with {p0}s rollback timer'**
  String netPlanCommitWithSRollbackTimer(Object p0);

  /// No description provided for @netPlanSaveGlobalNetworkSettings.
  ///
  /// In en, this message translates to:
  /// **'Save Global Network Settings'**
  String get netPlanSaveGlobalNetworkSettings;

  /// No description provided for @netPlanUpdatesTruenasHostnameDnsNameservers.
  ///
  /// In en, this message translates to:
  /// **'Updates TrueNAS hostname, DNS nameservers, and default gateways.'**
  String get netPlanUpdatesTruenasHostnameDnsNameservers;

  /// No description provided for @netPlanUpdateGlobalNetworkConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Update global network configuration'**
  String get netPlanUpdateGlobalNetworkConfiguration;

  /// No description provided for @netPlanUpdateStaticRoute.
  ///
  /// In en, this message translates to:
  /// **'Update Static Route'**
  String get netPlanUpdateStaticRoute;

  /// No description provided for @netPlanCreateStaticRoute.
  ///
  /// In en, this message translates to:
  /// **'Create Static Route'**
  String get netPlanCreateStaticRoute;

  /// No description provided for @netPlanConfiguresStaticRouteForDestination.
  ///
  /// In en, this message translates to:
  /// **'Configures static route for destination {p0}.'**
  String netPlanConfiguresStaticRouteForDestination(Object p0);

  /// No description provided for @netPlanUpdateRoute.
  ///
  /// In en, this message translates to:
  /// **'Update route #{p0}'**
  String netPlanUpdateRoute(Object p0);

  /// No description provided for @netPlanCreateRoute.
  ///
  /// In en, this message translates to:
  /// **'Create route {p0}'**
  String netPlanCreateRoute(Object p0);

  /// No description provided for @netPlanDeleteStaticRoute.
  ///
  /// In en, this message translates to:
  /// **'Delete Static Route'**
  String get netPlanDeleteStaticRoute;

  /// No description provided for @netPlanRemovesStaticRouteToVia.
  ///
  /// In en, this message translates to:
  /// **'Removes static route to {p0} via {p1}.'**
  String netPlanRemovesStaticRouteToVia(Object p0, Object p1);

  /// No description provided for @netPlanDeleteRoute.
  ///
  /// In en, this message translates to:
  /// **'Delete route #{p0}'**
  String netPlanDeleteRoute(Object p0);

  /// No description provided for @netPlanUpdateCronJob.
  ///
  /// In en, this message translates to:
  /// **'Update Cron Job'**
  String get netPlanUpdateCronJob;

  /// No description provided for @netPlanCreateCronJob.
  ///
  /// In en, this message translates to:
  /// **'Create Cron Job'**
  String get netPlanCreateCronJob;

  /// No description provided for @netPlanSavesScheduledCronJob.
  ///
  /// In en, this message translates to:
  /// **'Saves scheduled Cron job \"{p0}\".'**
  String netPlanSavesScheduledCronJob(Object p0);

  /// No description provided for @netPlanRunCronJobNow.
  ///
  /// In en, this message translates to:
  /// **'Run Cron Job Now'**
  String get netPlanRunCronJobNow;

  /// No description provided for @netPlanImmediatelyRunsAs.
  ///
  /// In en, this message translates to:
  /// **'Immediately runs as {p0}: {p1}'**
  String netPlanImmediatelyRunsAs(Object p0, Object p1);

  /// No description provided for @netPlanRunCronJob.
  ///
  /// In en, this message translates to:
  /// **'Run cron job #{p0}'**
  String netPlanRunCronJob(Object p0);

  /// No description provided for @netPlanDeleteCronJob.
  ///
  /// In en, this message translates to:
  /// **'Delete Cron Job'**
  String get netPlanDeleteCronJob;

  /// No description provided for @netPlanRemovesCronJob.
  ///
  /// In en, this message translates to:
  /// **'Removes Cron job \"{p0}\".'**
  String netPlanRemovesCronJob(Object p0);

  /// No description provided for @netPlanUpdateInitShutdownScript.
  ///
  /// In en, this message translates to:
  /// **'Update Init/Shutdown Script'**
  String get netPlanUpdateInitShutdownScript;

  /// No description provided for @netPlanCreateInitShutdownScript.
  ///
  /// In en, this message translates to:
  /// **'Create Init/Shutdown Script'**
  String get netPlanCreateInitShutdownScript;

  /// No description provided for @netPlanRunsAutomaticallyDuringTruenasPhase.
  ///
  /// In en, this message translates to:
  /// **'Runs automatically during TrueNAS {p0} phase.'**
  String netPlanRunsAutomaticallyDuringTruenasPhase(Object p0);

  /// No description provided for @netPlanUpdateInitScript.
  ///
  /// In en, this message translates to:
  /// **'Update init script #{p0}'**
  String netPlanUpdateInitScript(Object p0);

  /// No description provided for @netPlanCreateInitScript.
  ///
  /// In en, this message translates to:
  /// **'Create init script ({p0})'**
  String netPlanCreateInitScript(Object p0);

  /// No description provided for @netPlanDeleteInitShutdownScript.
  ///
  /// In en, this message translates to:
  /// **'Delete Init/Shutdown Script'**
  String get netPlanDeleteInitShutdownScript;

  /// No description provided for @netPlanRemoves.
  ///
  /// In en, this message translates to:
  /// **'Removes \"{p0}\" ({p1}).'**
  String netPlanRemoves(Object p0, Object p1);

  /// No description provided for @netPlanDeleteInitScript.
  ///
  /// In en, this message translates to:
  /// **'Delete init script #{p0}'**
  String netPlanDeleteInitScript(Object p0);

  /// No description provided for @netPlanActivateBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Activate Boot Environment \"{p0}\"'**
  String netPlanActivateBootEnvironment(Object p0);

  /// No description provided for @netPlanSetsAsActiveOnNext.
  ///
  /// In en, this message translates to:
  /// **'Sets \"{p0}\" as active on next TrueNAS reboot.'**
  String netPlanSetsAsActiveOnNext(Object p0);

  /// No description provided for @netPlanActivateBootEnv.
  ///
  /// In en, this message translates to:
  /// **'Activate boot env {p0}'**
  String netPlanActivateBootEnv(Object p0);

  /// No description provided for @netPlanKeepProtect.
  ///
  /// In en, this message translates to:
  /// **'Keep/Protect \"{p0}\"'**
  String netPlanKeepProtect(Object p0);

  /// No description provided for @netPlanUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock \"{p0}\"'**
  String netPlanUnlock(Object p0);

  /// No description provided for @netPlanPreventsAutomaticPruningOrAccidental.
  ///
  /// In en, this message translates to:
  /// **'Prevents automatic pruning or accidental deletion.'**
  String get netPlanPreventsAutomaticPruningOrAccidental;

  /// No description provided for @netPlanRemovesKeepProtection.
  ///
  /// In en, this message translates to:
  /// **'Removes keep protection.'**
  String get netPlanRemovesKeepProtection;

  /// No description provided for @netPlanSetKeep.
  ///
  /// In en, this message translates to:
  /// **'Set keep={p0}'**
  String netPlanSetKeep(Object p0);

  /// No description provided for @netPlanCloneBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Clone Boot Environment -> {p0}'**
  String netPlanCloneBootEnvironment(Object p0);

  /// No description provided for @netPlanClonesInto.
  ///
  /// In en, this message translates to:
  /// **'Clones \"{p0}\" into \"{p1}\".'**
  String netPlanClonesInto(Object p0, Object p1);

  /// No description provided for @netPlanDestroyBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Destroy Boot Environment \"{p0}\"'**
  String netPlanDestroyBootEnvironment(Object p0);

  /// No description provided for @netPlanPermanentlyDeletesInactiveBootEnvironme.
  ///
  /// In en, this message translates to:
  /// **'Permanently deletes inactive boot environment \"{p0}\" to reclaim boot-pool space.'**
  String netPlanPermanentlyDeletesInactiveBootEnvironme(Object p0);

  /// No description provided for @netPlanDestroyBootEnv.
  ///
  /// In en, this message translates to:
  /// **'Destroy boot env {p0}'**
  String netPlanDestroyBootEnv(Object p0);

  /// No description provided for @netPlanScrubOsBootPool.
  ///
  /// In en, this message translates to:
  /// **'Scrub OS Boot Pool'**
  String get netPlanScrubOsBootPool;

  /// No description provided for @netPlanRunsAnOnlineZfsChecksum.
  ///
  /// In en, this message translates to:
  /// **'Runs an online ZFS checksum scrub on the TrueNAS boot-pool.'**
  String get netPlanRunsAnOnlineZfsChecksum;

  /// No description provided for @netPlanStartBootPoolScrub.
  ///
  /// In en, this message translates to:
  /// **'Start boot-pool scrub'**
  String get netPlanStartBootPoolScrub;

  /// No description provided for @nasPlanUploadRestoreTruenasConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Upload & Restore TrueNAS Configuration'**
  String get nasPlanUploadRestoreTruenasConfiguration;

  /// No description provided for @nasPlanUploadsKbToReplacingAll.
  ///
  /// In en, this message translates to:
  /// **'Uploads \"{p0}\" ({p1} KB) to \"{p2}\", replacing all TrueNAS system configuration and triggering an automatic reboot.'**
  String nasPlanUploadsKbToReplacingAll(Object p0, Object p1, Object p2);

  /// No description provided for @nasPlanCriticalConfigRestoreOverwritesUsers.
  ///
  /// In en, this message translates to:
  /// **'CRITICAL: Config restore overwrites users, shares, networking, services, and tasks, then reboots TrueNAS automatically.'**
  String get nasPlanCriticalConfigRestoreOverwritesUsers;

  /// No description provided for @nasPlanUploadConfigArchiveViaTofu.
  ///
  /// In en, this message translates to:
  /// **'Upload config archive ({p0}) via TOFU HTTPS'**
  String nasPlanUploadConfigArchiveViaTofu(Object p0);

  /// No description provided for @protPlanUpdatePeriodicSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Update Periodic Snapshot Task'**
  String get protPlanUpdatePeriodicSnapshotTask;

  /// No description provided for @protPlanCreatePeriodicSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Create Periodic Snapshot Task'**
  String get protPlanCreatePeriodicSnapshotTask;

  /// No description provided for @protPlanConfiguresAutomaticZfsSnapshotRetentio.
  ///
  /// In en, this message translates to:
  /// **'Configures automatic ZFS snapshot retention and schedule for {p0}.'**
  String protPlanConfiguresAutomaticZfsSnapshotRetentio(Object p0);

  /// No description provided for @protPlanUpdateSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Update snapshot task #{p0}'**
  String protPlanUpdateSnapshotTask(Object p0);

  /// No description provided for @protPlanCreateSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Create snapshot task'**
  String get protPlanCreateSnapshotTask;

  /// No description provided for @protPlanRunPeriodicSnapshotNow.
  ///
  /// In en, this message translates to:
  /// **'Run Periodic Snapshot Now'**
  String get protPlanRunPeriodicSnapshotNow;

  /// No description provided for @protPlanImmediatelyTriggersSnapshotTaskOn.
  ///
  /// In en, this message translates to:
  /// **'Immediately triggers snapshot task #{p0} on {p1} (zero downtime).'**
  String protPlanImmediatelyTriggersSnapshotTaskOn(Object p0, Object p1);

  /// No description provided for @protPlanTriggerSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Trigger snapshot task #{p0}'**
  String protPlanTriggerSnapshotTask(Object p0);

  /// No description provided for @protPlanDeletePeriodicSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Periodic Snapshot Task'**
  String get protPlanDeletePeriodicSnapshotTask;

  /// No description provided for @protPlanStopsAutomatedSnapshotSchedulingFor.
  ///
  /// In en, this message translates to:
  /// **'Stops automated snapshot scheduling for {p0} (existing snapshots remain).'**
  String protPlanStopsAutomatedSnapshotSchedulingFor(Object p0);

  /// No description provided for @protPlanDeleteSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Delete snapshot task #{p0}'**
  String protPlanDeleteSnapshotTask(Object p0);

  /// No description provided for @protPlanUpdateCloudStorageCredential.
  ///
  /// In en, this message translates to:
  /// **'Update Cloud Storage Credential'**
  String get protPlanUpdateCloudStorageCredential;

  /// No description provided for @protPlanAddCloudStorageCredential.
  ///
  /// In en, this message translates to:
  /// **'Add Cloud Storage Credential'**
  String get protPlanAddCloudStorageCredential;

  /// No description provided for @protPlanSavesCloudCredentialSecretKeys.
  ///
  /// In en, this message translates to:
  /// **'Saves cloud credential \"{p0}\". Secret keys are redacted from previews and encrypted by TrueNAS.'**
  String protPlanSavesCloudCredentialSecretKeys(Object p0);

  /// No description provided for @protPlanUpdateCloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Update cloud credential #{p0}'**
  String protPlanUpdateCloudCredential(Object p0);

  /// No description provided for @protPlanCreateCloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Create cloud credential \"{p0}\"'**
  String protPlanCreateCloudCredential(Object p0);

  /// No description provided for @protPlanDeleteCloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Delete Cloud Credential'**
  String get protPlanDeleteCloudCredential;

  /// No description provided for @protPlanRemovesCloudCredentialEnsureNo.
  ///
  /// In en, this message translates to:
  /// **'Removes cloud credential \"{p0}\" (ensure no tasks reference it).'**
  String protPlanRemovesCloudCredentialEnsureNo(Object p0);

  /// No description provided for @protPlanUpdateCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Update Cloud Sync Task'**
  String get protPlanUpdateCloudSyncTask;

  /// No description provided for @protPlanCreateCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Create Cloud Sync Task'**
  String get protPlanCreateCloudSyncTask;

  /// No description provided for @protPlanConfiguresToSyncLocalFolders.
  ///
  /// In en, this message translates to:
  /// **'Configures \"{p0}\" to sync local folders with off-site cloud storage.'**
  String protPlanConfiguresToSyncLocalFolders(Object p0);

  /// No description provided for @protPlanUpdateCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Update cloud sync #{p0}'**
  String protPlanUpdateCloudSync(Object p0);

  /// No description provided for @protPlanCreateCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Create cloud sync \"{p0}\"'**
  String protPlanCreateCloudSync(Object p0);

  /// No description provided for @protPlanRunCloudSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Run Cloud Sync Now'**
  String get protPlanRunCloudSyncNow;

  /// No description provided for @protPlanImmediatelyTriggers.
  ///
  /// In en, this message translates to:
  /// **'Immediately triggers \"{p0}\" ({p1} / {p2}).'**
  String protPlanImmediatelyTriggers(Object p0, Object p1, Object p2);

  /// No description provided for @protPlanStartCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Start cloud sync #{p0}'**
  String protPlanStartCloudSync(Object p0);

  /// No description provided for @protPlanAbortCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Abort Cloud Sync Task'**
  String get protPlanAbortCloudSyncTask;

  /// No description provided for @protPlanSendsAnAbortRequestTo.
  ///
  /// In en, this message translates to:
  /// **'Sends an abort request to stop running task \"{p0}\".'**
  String protPlanSendsAnAbortRequestTo(Object p0);

  /// No description provided for @protPlanAbortCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Abort cloud sync #{p0}'**
  String protPlanAbortCloudSync(Object p0);

  /// No description provided for @protPlanDeleteCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Cloud Sync Task'**
  String get protPlanDeleteCloudSyncTask;

  /// No description provided for @protPlanDeletesCloudSyncTaskLocal.
  ///
  /// In en, this message translates to:
  /// **'Deletes cloud sync task \"{p0}\" (local and cloud files remain intact).'**
  String protPlanDeletesCloudSyncTaskLocal(Object p0);

  /// No description provided for @protPlanDeleteCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Delete cloud sync #{p0}'**
  String protPlanDeleteCloudSync(Object p0);

  /// No description provided for @protPlanUpdateEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Update Encrypted Cloud Backup'**
  String get protPlanUpdateEncryptedCloudBackup;

  /// No description provided for @protPlanCreateEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Create Encrypted Cloud Backup'**
  String get protPlanCreateEncryptedCloudBackup;

  /// No description provided for @protPlanConfiguresDeduplicatedEncryptedResticS.
  ///
  /// In en, this message translates to:
  /// **'Configures deduplicated encrypted Restic snapshots for \"{p0}\". Store the backup password safely offline.'**
  String protPlanConfiguresDeduplicatedEncryptedResticS(Object p0);

  /// No description provided for @protPlanUpdateCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Update cloud backup #{p0}'**
  String protPlanUpdateCloudBackup(Object p0);

  /// No description provided for @protPlanCreateCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Create cloud backup \"{p0}\"'**
  String protPlanCreateCloudBackup(Object p0);

  /// No description provided for @protPlanRunEncryptedCloudBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Run Encrypted Cloud Backup Now'**
  String get protPlanRunEncryptedCloudBackupNow;

  /// No description provided for @protPlanImmediatelyRunsEncryptedIncrementalBac.
  ///
  /// In en, this message translates to:
  /// **'Immediately runs encrypted incremental backup \"{p0}\".'**
  String protPlanImmediatelyRunsEncryptedIncrementalBac(Object p0);

  /// No description provided for @protPlanStartCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Start cloud backup #{p0}'**
  String protPlanStartCloudBackup(Object p0);

  /// No description provided for @protPlanAbortEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Abort Encrypted Cloud Backup'**
  String get protPlanAbortEncryptedCloudBackup;

  /// No description provided for @protPlanAbortsRunningEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Aborts running encrypted cloud backup \"{p0}\".'**
  String protPlanAbortsRunningEncryptedCloudBackup(Object p0);

  /// No description provided for @protPlanAbortCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Abort cloud backup #{p0}'**
  String protPlanAbortCloudBackup(Object p0);

  /// No description provided for @protPlanDeleteCloudBackupTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Cloud Backup Task'**
  String get protPlanDeleteCloudBackupTask;

  /// No description provided for @protPlanDeletesTaskCloudResticRepository.
  ///
  /// In en, this message translates to:
  /// **'Deletes task \"{p0}\" (cloud Restic repository data remains intact).'**
  String protPlanDeletesTaskCloudResticRepository(Object p0);

  /// No description provided for @protPlanDeleteCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Delete cloud backup #{p0}'**
  String protPlanDeleteCloudBackup(Object p0);

  /// No description provided for @protPlanUpdateSshKeychainCredential.
  ///
  /// In en, this message translates to:
  /// **'Update SSH Keychain Credential'**
  String get protPlanUpdateSshKeychainCredential;

  /// No description provided for @protPlanCreateSshKeychainCredential.
  ///
  /// In en, this message translates to:
  /// **'Create SSH Keychain Credential'**
  String get protPlanCreateSshKeychainCredential;

  /// No description provided for @protPlanSavesForZfsReplicationAnd.
  ///
  /// In en, this message translates to:
  /// **'Saves \"{p0}\" for ZFS Replication and Rsync SSH transport (private keys are redacted).'**
  String protPlanSavesForZfsReplicationAnd(Object p0);

  /// No description provided for @protPlanUpdateKeychain.
  ///
  /// In en, this message translates to:
  /// **'Update keychain #{p0}'**
  String protPlanUpdateKeychain(Object p0);

  /// No description provided for @protPlanCreateKeychain.
  ///
  /// In en, this message translates to:
  /// **'Create keychain \"{p0}\"'**
  String protPlanCreateKeychain(Object p0);

  /// No description provided for @protPlanDeleteSshKeychainCredential.
  ///
  /// In en, this message translates to:
  /// **'Delete SSH Keychain Credential'**
  String get protPlanDeleteSshKeychainCredential;

  /// No description provided for @protPlanRemovesEnsureNoReplicationOr.
  ///
  /// In en, this message translates to:
  /// **'Removes \"{p0}\" (ensure no replication or rsync tasks depend on it).'**
  String protPlanRemovesEnsureNoReplicationOr(Object p0);

  /// No description provided for @protPlanDeleteKeychainCredential.
  ///
  /// In en, this message translates to:
  /// **'Delete keychain credential #{p0}'**
  String protPlanDeleteKeychainCredential(Object p0);

  /// No description provided for @protPlanUpdateZfsReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'Update ZFS Replication Task'**
  String get protPlanUpdateZfsReplicationTask;

  /// No description provided for @protPlanCreateZfsReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'Create ZFS Replication Task'**
  String get protPlanCreateZfsReplicationTask;

  /// No description provided for @protPlanConfiguresForIncrementalZfsSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Configures \"{p0}\" for incremental ZFS snapshot replication (local pool-to-pool or remote SSH).'**
  String protPlanConfiguresForIncrementalZfsSnapshot(Object p0);

  /// No description provided for @protPlanUpdateReplication.
  ///
  /// In en, this message translates to:
  /// **'Update replication #{p0}'**
  String protPlanUpdateReplication(Object p0);

  /// No description provided for @protPlanCreateReplication.
  ///
  /// In en, this message translates to:
  /// **'Create replication \"{p0}\"'**
  String protPlanCreateReplication(Object p0);

  /// No description provided for @protPlanRunZfsReplicationNow.
  ///
  /// In en, this message translates to:
  /// **'Run ZFS Replication Now'**
  String get protPlanRunZfsReplicationNow;

  /// No description provided for @protPlanImmediatelyRunsReplicatingSnapshotsTo.
  ///
  /// In en, this message translates to:
  /// **'Immediately runs \"{p0}\" replicating snapshots to {p1}.'**
  String protPlanImmediatelyRunsReplicatingSnapshotsTo(Object p0, Object p1);

  /// No description provided for @protPlanRunReplication.
  ///
  /// In en, this message translates to:
  /// **'Run replication #{p0}'**
  String protPlanRunReplication(Object p0);

  /// No description provided for @protPlanDeleteZfsReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'Delete ZFS Replication Task'**
  String get protPlanDeleteZfsReplicationTask;

  /// No description provided for @protPlanDeletesReplicationTaskSourceAnd.
  ///
  /// In en, this message translates to:
  /// **'Deletes replication task \"{p0}\" (source and target datasets remain untouched).'**
  String protPlanDeletesReplicationTaskSourceAnd(Object p0);

  /// No description provided for @protPlanDeleteReplication.
  ///
  /// In en, this message translates to:
  /// **'Delete replication #{p0}'**
  String protPlanDeleteReplication(Object p0);

  /// No description provided for @protPlanUpdateRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Update Rsync Task'**
  String get protPlanUpdateRsyncTask;

  /// No description provided for @protPlanCreateRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Create Rsync Task'**
  String get protPlanCreateRsyncTask;

  /// No description provided for @protPlanConfiguresFileLevelIncrementalRsync.
  ///
  /// In en, this message translates to:
  /// **'Configures file-level incremental Rsync task \"{p0}\".'**
  String protPlanConfiguresFileLevelIncrementalRsync(Object p0);

  /// No description provided for @protPlanRunRsyncTaskNow.
  ///
  /// In en, this message translates to:
  /// **'Run Rsync Task Now'**
  String get protPlanRunRsyncTaskNow;

  /// No description provided for @protPlanImmediatelyRunsRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Immediately runs Rsync task \"{p0}\".'**
  String protPlanImmediatelyRunsRsyncTask(Object p0);

  /// No description provided for @protPlanRunRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Run rsync task #{p0}'**
  String protPlanRunRsyncTask(Object p0);

  /// No description provided for @protPlanDeleteRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Delete Rsync Task'**
  String get protPlanDeleteRsyncTask;

  /// No description provided for @protPlanDeletesRsyncTaskSyncedFiles.
  ///
  /// In en, this message translates to:
  /// **'Deletes Rsync task \"{p0}\" (synced files are kept).'**
  String protPlanDeletesRsyncTaskSyncedFiles(Object p0);

  /// No description provided for @sharePlanUpdateSmbShare.
  ///
  /// In en, this message translates to:
  /// **'Update SMB Share \"{p0}\"'**
  String sharePlanUpdateSmbShare(Object p0);

  /// No description provided for @sharePlanUpdatesSmbShareStatusPurpose.
  ///
  /// In en, this message translates to:
  /// **'Updates SMB share status, purpose preset, guest access, and browsing options.'**
  String get sharePlanUpdatesSmbShareStatusPurpose;

  /// No description provided for @sharePlanUpdateSmbShareAcl.
  ///
  /// In en, this message translates to:
  /// **'Update SMB Share ACL'**
  String get sharePlanUpdateSmbShareAcl;

  /// No description provided for @sharePlanUpdatesShareLevelSmbAcl.
  ///
  /// In en, this message translates to:
  /// **'Updates Share-level SMB ACL for \"{p0}\" without altering underlying filesystem ACLs.'**
  String sharePlanUpdatesShareLevelSmbAcl(Object p0);

  /// No description provided for @sharePlanSaveShareAcl.
  ///
  /// In en, this message translates to:
  /// **'Save \"{p0}\" Share ACL'**
  String sharePlanSaveShareAcl(Object p0);

  /// No description provided for @sharePlanUpdateNfsShareExport.
  ///
  /// In en, this message translates to:
  /// **'Update NFS Share Export'**
  String get sharePlanUpdateNfsShareExport;

  /// No description provided for @sharePlanCreateNfsShareExport.
  ///
  /// In en, this message translates to:
  /// **'Create NFS Share Export'**
  String get sharePlanCreateNfsShareExport;

  /// No description provided for @sharePlanConfiguresNfsExportAndClient.
  ///
  /// In en, this message translates to:
  /// **'Configures NFS export and client allowlist for {p0}.'**
  String sharePlanConfiguresNfsExportAndClient(Object p0);

  /// No description provided for @sharePlanNoAuthorizedNetworksOrHosts.
  ///
  /// In en, this message translates to:
  /// **'No authorized networks or hosts configured — any host on the network can mount this NFS share! Restricting to a LAN CIDR is strongly recommended.'**
  String get sharePlanNoAuthorizedNetworksOrHosts;

  /// No description provided for @sharePlanUpdateNfsShare.
  ///
  /// In en, this message translates to:
  /// **'Update NFS share #{p0}'**
  String sharePlanUpdateNfsShare(Object p0);

  /// No description provided for @sharePlanCreateNfsShare.
  ///
  /// In en, this message translates to:
  /// **'Create NFS share {p0}'**
  String sharePlanCreateNfsShare(Object p0);

  /// No description provided for @sharePlanDeleteNfsShare.
  ///
  /// In en, this message translates to:
  /// **'Delete NFS Share'**
  String get sharePlanDeleteNfsShare;

  /// No description provided for @sharePlanStopsExportingUnderlyingDatasetAnd.
  ///
  /// In en, this message translates to:
  /// **'Stops exporting {p0} (underlying dataset and files remain intact).'**
  String sharePlanStopsExportingUnderlyingDatasetAnd(Object p0);

  /// No description provided for @sharePlanDeleteNfsExport.
  ///
  /// In en, this message translates to:
  /// **'Delete NFS export #{p0}'**
  String sharePlanDeleteNfsExport(Object p0);

  /// No description provided for @sharePlanUpdateUser.
  ///
  /// In en, this message translates to:
  /// **'Update User \"{p0}\"'**
  String sharePlanUpdateUser(Object p0);

  /// No description provided for @sharePlanUpdateGroup.
  ///
  /// In en, this message translates to:
  /// **'Update Group \"{p0}\"'**
  String sharePlanUpdateGroup(Object p0);

  /// No description provided for @sharePlanCreateGroup.
  ///
  /// In en, this message translates to:
  /// **'Create Group \"{p0}\"'**
  String sharePlanCreateGroup(Object p0);

  /// No description provided for @sharePlanConfiguresGroupGidSmbSupport.
  ///
  /// In en, this message translates to:
  /// **'Configures group GID, SMB support, and member assignments.'**
  String get sharePlanConfiguresGroupGidSmbSupport;

  /// No description provided for @sharePlanDeleteGroup.
  ///
  /// In en, this message translates to:
  /// **'Delete Group \"{p0}\"'**
  String sharePlanDeleteGroup(Object p0);

  /// No description provided for @sharePlanDeletesLocalGroupGidMember.
  ///
  /// In en, this message translates to:
  /// **'Deletes local group \"{p0}\" (GID {p1}); member user accounts remain.'**
  String sharePlanDeletesLocalGroupGidMember(Object p0, Object p1);

  /// No description provided for @sharePlanImportExistingPool.
  ///
  /// In en, this message translates to:
  /// **'Import Existing Pool \"{p0}\"'**
  String sharePlanImportExistingPool(Object p0);

  /// No description provided for @sharePlanImportsExistingZfsPoolGuid.
  ///
  /// In en, this message translates to:
  /// **'Imports existing ZFS pool \"{p0}\" (GUID: {p1}) online without erasing data.'**
  String sharePlanImportsExistingZfsPoolGuid(Object p0, Object p1);

  /// No description provided for @sharePlanImportPool.
  ///
  /// In en, this message translates to:
  /// **'Import pool \"{p0}\"'**
  String sharePlanImportPool(Object p0);

  /// No description provided for @sharePlanExpandPool.
  ///
  /// In en, this message translates to:
  /// **'Expand Pool \"{p0}\"'**
  String sharePlanExpandPool(Object p0);

  /// No description provided for @sharePlanExpandsZfsPoolOnlineTo.
  ///
  /// In en, this message translates to:
  /// **'Expands ZFS pool \"{p0}\" online to claim full capacity after upgrading member drives.'**
  String sharePlanExpandsZfsPoolOnlineTo(String p0);

  /// No description provided for @sharePlanAttachMirrorDiskTo.
  ///
  /// In en, this message translates to:
  /// **'Attach Mirror Disk to \"{p0}\"'**
  String sharePlanAttachMirrorDiskTo(Object p0);

  /// No description provided for @sharePlanAttachesUnusedDriveToVdev.
  ///
  /// In en, this message translates to:
  /// **'Attaches unused drive {p0} ({p1}) to {p2} vdev ({p3}) for mirror redundancy.'**
  String sharePlanAttachesUnusedDriveToVdev(
    String p0,
    String p1,
    String p2,
    String p3,
  );

  /// No description provided for @sharePlanDestructiveWarningAllExistingData.
  ///
  /// In en, this message translates to:
  /// **'Destructive warning: all existing data on {p0} will be permanently erased during resilver.'**
  String sharePlanDestructiveWarningAllExistingData(Object p0);

  /// No description provided for @sharePlanAttachToVdev.
  ///
  /// In en, this message translates to:
  /// **'Attach {p0} to vdev {p1}'**
  String sharePlanAttachToVdev(Object p0, Object p1);

  /// No description provided for @sharePlanUpgradeZfsFeatureFlagsOn.
  ///
  /// In en, this message translates to:
  /// **'Upgrade ZFS Feature Flags on \"{p0}\"'**
  String sharePlanUpgradeZfsFeatureFlagsOn(Object p0);

  /// No description provided for @sharePlanEnablesTheLatestOpenzfsFeature.
  ///
  /// In en, this message translates to:
  /// **'Enables the latest OpenZFS feature flags supported by this TrueNAS release.'**
  String get sharePlanEnablesTheLatestOpenzfsFeature;

  /// No description provided for @sharePlanIrreversibleOneWayOperationAfter.
  ///
  /// In en, this message translates to:
  /// **'Irreversible one-way operation: after upgrading, older TrueNAS / OpenZFS versions will NOT be able to import this pool!'**
  String get sharePlanIrreversibleOneWayOperationAfter;

  /// No description provided for @sharePlanUpgradeZfsFlagsOn.
  ///
  /// In en, this message translates to:
  /// **'Upgrade ZFS flags on \"{p0}\"'**
  String sharePlanUpgradeZfsFlagsOn(Object p0);

  /// No description provided for @sharePlanDestroyExportPool.
  ///
  /// In en, this message translates to:
  /// **'Destroy & Export Pool \"{p0}\"'**
  String sharePlanDestroyExportPool(Object p0);

  /// No description provided for @sharePlanExportDisconnectPool.
  ///
  /// In en, this message translates to:
  /// **'Export / Disconnect Pool \"{p0}\"'**
  String sharePlanExportDisconnectPool(Object p0);

  /// No description provided for @sharePlanWarningPermanentlyWipesAllData.
  ///
  /// In en, this message translates to:
  /// **'WARNING: Permanently wipes all data on \"{p0}\" and disconnects it!'**
  String sharePlanWarningPermanentlyWipesAllData(Object p0);

  /// No description provided for @sharePlanSafelyUnmountsWhilePreservingOn.
  ///
  /// In en, this message translates to:
  /// **'Safely unmounts \"{p0}\" while preserving on-disk data for later import.'**
  String sharePlanSafelyUnmountsWhilePreservingOn(Object p0);

  /// No description provided for @sharePlanCriticalDestroyTrueIsChecked.
  ///
  /// In en, this message translates to:
  /// **'CRITICAL: destroy=true is checked — all datasets, snapshots, and files will be permanently destroyed!'**
  String get sharePlanCriticalDestroyTrueIsChecked;

  /// No description provided for @sharePlanOnDiskDataIsPreserved.
  ///
  /// In en, this message translates to:
  /// **'On-disk data is preserved (destroy=false), though shares/apps on this pool will stop until re-imported.'**
  String get sharePlanOnDiskDataIsPreserved;

  /// No description provided for @sharePlanExportPool.
  ///
  /// In en, this message translates to:
  /// **'Export pool \"{p0}\"'**
  String sharePlanExportPool(Object p0);

  /// No description provided for @sharePlanUpdateGlobalWebshareSettings.
  ///
  /// In en, this message translates to:
  /// **'Update Global WebShare Settings'**
  String get sharePlanUpdateGlobalWebshareSettings;

  /// No description provided for @sharePlanUpdatesWebshareSearchIndexingPasskey.
  ///
  /// In en, this message translates to:
  /// **'Updates WebShare search indexing, Passkey policy, and AI MCP server access.'**
  String get sharePlanUpdatesWebshareSearchIndexingPasskey;

  /// No description provided for @sharePlanSecurityNoticeAiMcpWrite.
  ///
  /// In en, this message translates to:
  /// **'Security notice: AI MCP write access enabled — assistants can create new files/folders (existing files cannot be overwritten/deleted).'**
  String get sharePlanSecurityNoticeAiMcpWrite;

  /// No description provided for @sharePlanUpdateWebshareServiceConfig.
  ///
  /// In en, this message translates to:
  /// **'Update WebShare service config'**
  String get sharePlanUpdateWebshareServiceConfig;

  /// No description provided for @sharePlanUpdateWebshare.
  ///
  /// In en, this message translates to:
  /// **'Update WebShare \"{p0}\"'**
  String sharePlanUpdateWebshare(Object p0);

  /// No description provided for @sharePlanCreateWebshare.
  ///
  /// In en, this message translates to:
  /// **'Create WebShare \"{p0}\"'**
  String sharePlanCreateWebshare(Object p0);

  /// No description provided for @sharePlanPublishesOverTruenas270.
  ///
  /// In en, this message translates to:
  /// **'Publishes {p0} over TrueNAS 27.0 WebShare for browser access and TrueSearch indexing.'**
  String sharePlanPublishesOverTruenas270(Object p0);

  /// No description provided for @sharePlanUpdateWebshareShare.
  ///
  /// In en, this message translates to:
  /// **'Update WebShare share'**
  String get sharePlanUpdateWebshareShare;

  /// No description provided for @sharePlanCreateWebshareShare.
  ///
  /// In en, this message translates to:
  /// **'Create WebShare share'**
  String get sharePlanCreateWebshareShare;

  /// No description provided for @sharePlanDeleteWebshare.
  ///
  /// In en, this message translates to:
  /// **'Delete WebShare \"{p0}\"'**
  String sharePlanDeleteWebshare(Object p0);

  /// No description provided for @sharePlanRemovesWebsharePublicationForAnd.
  ///
  /// In en, this message translates to:
  /// **'Removes WebShare publication for {p0} and disconnects active browser clients (underlying ZFS files stay intact).'**
  String sharePlanRemovesWebsharePublicationForAnd(Object p0);

  /// No description provided for @sharePlanDeleteWebshareEntry.
  ///
  /// In en, this message translates to:
  /// **'Delete WebShare entry'**
  String get sharePlanDeleteWebshareEntry;

  /// No description provided for @sharePlanUpdateNativeS3ServiceConfig.
  ///
  /// In en, this message translates to:
  /// **'Update Native S3 Service Config'**
  String get sharePlanUpdateNativeS3ServiceConfig;

  /// No description provided for @sharePlanUpdatesTruenas270Native.
  ///
  /// In en, this message translates to:
  /// **'Updates TrueNAS 27.0 native S3 listeners, TLS, region, and managed root dataset.'**
  String get sharePlanUpdatesTruenas270Native;

  /// No description provided for @sharePlanNoticeChangingListenersReactorThreads.
  ///
  /// In en, this message translates to:
  /// **'Notice: Changing listeners, reactor threads, or region will restart the S3 service.'**
  String get sharePlanNoticeChangingListenersReactorThreads;

  /// No description provided for @sharePlanUpdateS3GlobalConfig.
  ///
  /// In en, this message translates to:
  /// **'Update S3 global config'**
  String get sharePlanUpdateS3GlobalConfig;

  /// No description provided for @sharePlanUpdateS3Bucket.
  ///
  /// In en, this message translates to:
  /// **'Update S3 Bucket \"{p0}\"'**
  String sharePlanUpdateS3Bucket(Object p0);

  /// No description provided for @sharePlanCreateS3Bucket.
  ///
  /// In en, this message translates to:
  /// **'Create S3 Bucket \"{p0}\"'**
  String sharePlanCreateS3Bucket(Object p0);

  /// No description provided for @sharePlanUpdatesS3BucketEnabledState.
  ///
  /// In en, this message translates to:
  /// **'Updates S3 bucket enabled state and ownership.'**
  String get sharePlanUpdatesS3BucketEnabledState;

  /// No description provided for @sharePlanExposesExistingDatasetAsA.
  ///
  /// In en, this message translates to:
  /// **'Exposes existing dataset {p0} as a read-only S3 bucket (DATASET layout) without modifying SMB/NFS files.'**
  String sharePlanExposesExistingDatasetAsA(Object p0);

  /// No description provided for @sharePlanCreatesANativeReadWrite.
  ///
  /// In en, this message translates to:
  /// **'Creates a native read-write ZFS-backed S3 bucket \"{p0}\" inheriting ZFS snapshots & quotas.'**
  String sharePlanCreatesANativeReadWrite(Object p0);

  /// No description provided for @sharePlanDeregisterS3Bucket.
  ///
  /// In en, this message translates to:
  /// **'Deregister S3 Bucket \"{p0}\"'**
  String sharePlanDeregisterS3Bucket(Object p0);

  /// No description provided for @sharePlanStopsServingS3BucketIts.
  ///
  /// In en, this message translates to:
  /// **'Stops serving S3 bucket \"{p0}\". Its underlying ZFS dataset ({p1}) and objects remain safely intact on disk.'**
  String sharePlanStopsServingS3BucketIts(Object p0, Object p1);

  /// No description provided for @sharePlanCreateS3AccessKey.
  ///
  /// In en, this message translates to:
  /// **'Create S3 Access Key \"{p0}\"'**
  String sharePlanCreateS3AccessKey(Object p0);

  /// No description provided for @sharePlanIssuesASigv4S3Credential.
  ///
  /// In en, this message translates to:
  /// **'Issues a SigV4 S3 credential pair bound to {p0} (cannot log into TrueNAS admin API). Secret is revealed once only.'**
  String sharePlanIssuesASigv4S3Credential(Object p0);

  /// No description provided for @sharePlanIssueS3Sigv4AccessKey.
  ///
  /// In en, this message translates to:
  /// **'Issue S3 SigV4 access key'**
  String get sharePlanIssueS3Sigv4AccessKey;

  /// No description provided for @sharePlanDeleteS3AccessKey.
  ///
  /// In en, this message translates to:
  /// **'Delete S3 Access Key \"{p0}\"'**
  String sharePlanDeleteS3AccessKey(Object p0);

  /// No description provided for @sharePlanRevokesKeyBackupClientsSigning.
  ///
  /// In en, this message translates to:
  /// **'Revokes key {p0}; backup clients signing requests with it will immediately lose S3 access.'**
  String sharePlanRevokesKeyBackupClientsSigning(Object p0);

  /// No description provided for @vmPlanImmediatelyCutsPowerToUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Immediately cuts power to \"{p0}\" — unsaved guest data may be lost.'**
  String vmPlanImmediatelyCutsPowerToUnsaved(String p0);

  /// No description provided for @vmPlanSendsCommandTo.
  ///
  /// In en, this message translates to:
  /// **'Sends {p0} command to \"{p1}\".'**
  String vmPlanSendsCommandTo(Object p0, Object p1);

  /// No description provided for @vmPlanWarningPreferGracefulShutdownAcpi.
  ///
  /// In en, this message translates to:
  /// **'Warning: Prefer Graceful Shutdown (ACPI); use Force Power Off only when the guest is hung.'**
  String get vmPlanWarningPreferGracefulShutdownAcpi;

  /// No description provided for @vmPlanUpdateVm.
  ///
  /// In en, this message translates to:
  /// **'Update VM \"{p0}\"'**
  String vmPlanUpdateVm(Object p0);

  /// No description provided for @vmPlanCreateVm.
  ///
  /// In en, this message translates to:
  /// **'Create VM \"{p0}\"'**
  String vmPlanCreateVm(Object p0);

  /// No description provided for @vmPlanAttachVirtualDevice.
  ///
  /// In en, this message translates to:
  /// **'Attach virtual device ({p0})'**
  String vmPlanAttachVirtualDevice(Object p0);

  /// No description provided for @vmPlanCloneVm.
  ///
  /// In en, this message translates to:
  /// **'Clone VM \"{p0}\"'**
  String vmPlanCloneVm(Object p0);

  /// No description provided for @vmPlanClonesIntoNewVm.
  ///
  /// In en, this message translates to:
  /// **'Clones \"{p0}\" into new VM \"{p1}\".'**
  String vmPlanClonesIntoNewVm(String p0, String p1);

  /// No description provided for @vmPlanDeleteVm.
  ///
  /// In en, this message translates to:
  /// **'Delete VM \"{p0}\"'**
  String vmPlanDeleteVm(Object p0);

  /// No description provided for @vmPlanDangerDeletesAndPermanentlyDestroys.
  ///
  /// In en, this message translates to:
  /// **'DANGER: Deletes \"{p0}\" AND permanently destroys attached ZVOL disks!'**
  String vmPlanDangerDeletesAndPermanentlyDestroys(Object p0);

  /// No description provided for @vmPlanDeletesVmDefinitionSafeDefault.
  ///
  /// In en, this message translates to:
  /// **'Deletes VM definition \"{p0}\" (safe default: attached ZVOL disks are kept).'**
  String vmPlanDeletesVmDefinitionSafeDefault(Object p0);

  /// No description provided for @vmPlanZvolsTrueIsEnabledAll.
  ///
  /// In en, this message translates to:
  /// **'zvols=true is enabled: all data on attached ZVOL disks will be permanently erased!'**
  String get vmPlanZvolsTrueIsEnabledAll;

  /// No description provided for @vmPlanUpdateVmDevice.
  ///
  /// In en, this message translates to:
  /// **'Update VM Device ({p0})'**
  String vmPlanUpdateVmDevice(Object p0);

  /// No description provided for @vmPlanAddVmDevice.
  ///
  /// In en, this message translates to:
  /// **'Add VM Device ({p0})'**
  String vmPlanAddVmDevice(Object p0);

  /// No description provided for @vmPlanConfiguresVmVirtualHardwareTakes.
  ///
  /// In en, this message translates to:
  /// **'Configures VM virtual hardware (takes effect on next VM boot).'**
  String get vmPlanConfiguresVmVirtualHardwareTakes;

  /// No description provided for @vmPlanUpdateDevice.
  ///
  /// In en, this message translates to:
  /// **'Update device #{p0}'**
  String vmPlanUpdateDevice(Object p0);

  /// No description provided for @vmPlanCreateDevice.
  ///
  /// In en, this message translates to:
  /// **'Create {p0} device'**
  String vmPlanCreateDevice(Object p0);

  /// No description provided for @vmPlanRemoveVmDevice.
  ///
  /// In en, this message translates to:
  /// **'Remove VM Device ({p0})'**
  String vmPlanRemoveVmDevice(Object p0);

  /// No description provided for @vmPlanDetachesFromTheVmUnderlying.
  ///
  /// In en, this message translates to:
  /// **'Detaches {p0} from the VM (underlying ZVOL data stays intact).'**
  String vmPlanDetachesFromTheVmUnderlying(Object p0);

  /// No description provided for @vmPlanDeleteDevice.
  ///
  /// In en, this message translates to:
  /// **'Delete device #{p0}'**
  String vmPlanDeleteDevice(Object p0);

  /// No description provided for @vmPlanStartLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Start LXC Container \"{p0}\"'**
  String vmPlanStartLxcContainer(Object p0);

  /// No description provided for @vmPlanStartsLxcSystemContainerRoot.
  ///
  /// In en, this message translates to:
  /// **'Starts LXC system container \"{p0}\" (root dataset: {p1}).'**
  String vmPlanStartsLxcSystemContainerRoot(Object p0, Object p1);

  /// No description provided for @vmPlanStartContainer.
  ///
  /// In en, this message translates to:
  /// **'Start container #{p0}'**
  String vmPlanStartContainer(Object p0);

  /// No description provided for @vmPlanForceKillContainer.
  ///
  /// In en, this message translates to:
  /// **'Force Kill Container \"{p0}\"'**
  String vmPlanForceKillContainer(Object p0);

  /// No description provided for @vmPlanGracefullyStopContainer.
  ///
  /// In en, this message translates to:
  /// **'Gracefully Stop Container \"{p0}\"'**
  String vmPlanGracefullyStopContainer(Object p0);

  /// No description provided for @vmPlanImmediatelyKillsContainerProcessesUnsave.
  ///
  /// In en, this message translates to:
  /// **'Immediately kills container processes; unsaved guest writes may be lost.'**
  String get vmPlanImmediatelyKillsContainerProcessesUnsave;

  /// No description provided for @vmPlanSendsCleanShutdownSignalFalls.
  ///
  /// In en, this message translates to:
  /// **'Sends clean shutdown signal (falls back to force after {p0}s).'**
  String vmPlanSendsCleanShutdownSignalFalls(String p0);

  /// No description provided for @vmPlanCautionForceKillTerminatesImmediately.
  ///
  /// In en, this message translates to:
  /// **'Caution: Force kill terminates immediately; use only when unresponsive.'**
  String get vmPlanCautionForceKillTerminatesImmediately;

  /// No description provided for @vmPlanUpdateLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Update LXC Container \"{p0}\"'**
  String vmPlanUpdateLxcContainer(Object p0);

  /// No description provided for @vmPlanUpdatesDescriptionMemoryCapCpu.
  ///
  /// In en, this message translates to:
  /// **'Updates description, memory cap, CPU pinning, autostart, and shutdown timeout (resource caps apply on next start).'**
  String get vmPlanUpdatesDescriptionMemoryCapCpu;

  /// No description provided for @vmPlanUpdateContainerParameters.
  ///
  /// In en, this message translates to:
  /// **'Update container parameters'**
  String get vmPlanUpdateContainerParameters;

  /// No description provided for @vmPlanDeleteLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Delete LXC Container \"{p0}\"'**
  String vmPlanDeleteLxcContainer(Object p0);

  /// No description provided for @vmPlanWarningPermanentlyDestroysTheContainer.
  ///
  /// In en, this message translates to:
  /// **'WARNING: Permanently destroys the container AND all child datasets, snapshots, and clones!'**
  String get vmPlanWarningPermanentlyDestroysTheContainer;

  /// No description provided for @vmPlanDeletesContainerSafeDefaultRecursive.
  ///
  /// In en, this message translates to:
  /// **'Deletes container \"{p0}\" (safe default recursive=false refuses deletion if child datasets or snapshots exist).'**
  String vmPlanDeletesContainerSafeDefaultRecursive(Object p0);

  /// No description provided for @vmPlanCriticalRecursiveTruePermanentlyDestroys.
  ///
  /// In en, this message translates to:
  /// **'CRITICAL: recursive=true permanently destroys child datasets, snapshots, and clones — cannot be recovered!'**
  String get vmPlanCriticalRecursiveTruePermanentlyDestroys;

  /// No description provided for @vmPlanForceTrueEnabledRunningContainer.
  ///
  /// In en, this message translates to:
  /// **'force=true enabled: running container will be torn down first.'**
  String get vmPlanForceTrueEnabledRunningContainer;

  /// No description provided for @vmPlanDeleteContainer.
  ///
  /// In en, this message translates to:
  /// **'Delete container #{p0}'**
  String vmPlanDeleteContainer(Object p0);

  /// No description provided for @vmPlanUpdateGlobalLxcSettings.
  ///
  /// In en, this message translates to:
  /// **'Update Global LXC Settings'**
  String get vmPlanUpdateGlobalLxcSettings;

  /// No description provided for @vmPlanUpdatesDefaultLxcContainerPool.
  ///
  /// In en, this message translates to:
  /// **'Updates default LXC container pool, bridge interface, and IPv4/IPv6 bridge networks.'**
  String get vmPlanUpdatesDefaultLxcContainerPool;

  /// No description provided for @vmPlanUpdateGlobalLxcConfig.
  ///
  /// In en, this message translates to:
  /// **'Update global LXC config'**
  String get vmPlanUpdateGlobalLxcConfig;

  /// No description provided for @auditCheckTruenasOsVersion.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS OS Version'**
  String get auditCheckTruenasOsVersion;

  /// No description provided for @auditCheckDockerAppsPool.
  ///
  /// In en, this message translates to:
  /// **'Docker Apps Pool'**
  String get auditCheckDockerAppsPool;

  /// No description provided for @auditCheckEncryptedRemoteEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Remote Endpoint'**
  String get auditCheckEncryptedRemoteEndpoint;

  /// No description provided for @auditCheckStoragePoolRedundancy.
  ///
  /// In en, this message translates to:
  /// **'Storage Pool Redundancy'**
  String get auditCheckStoragePoolRedundancy;

  /// No description provided for @auditCheckNoPools.
  ///
  /// In en, this message translates to:
  /// **'No pools'**
  String get auditCheckNoPools;

  /// No description provided for @auditCheckStripePool.
  ///
  /// In en, this message translates to:
  /// **'STRIPE pool'**
  String get auditCheckStripePool;

  /// No description provided for @auditCheckProtected.
  ///
  /// In en, this message translates to:
  /// **'{p0} protected'**
  String auditCheckProtected(Object p0);

  /// No description provided for @auditCheckRecommendedMirrorRaidz1Raidz2Redunda.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Mirror / RAIDZ1 / RAIDZ2 redundancy'**
  String get auditCheckRecommendedMirrorRaidz1Raidz2Redunda;

  /// No description provided for @auditCheckNoStoragePoolCreatedYet.
  ///
  /// In en, this message translates to:
  /// **'No storage pool created yet'**
  String get auditCheckNoStoragePoolCreatedYet;

  /// No description provided for @auditCheckZeroRedundancyStripePoolDetected.
  ///
  /// In en, this message translates to:
  /// **'Zero-redundancy STRIPE pool detected'**
  String get auditCheckZeroRedundancyStripePoolDetected;

  /// No description provided for @auditCheckPoolSProtected.
  ///
  /// In en, this message translates to:
  /// **'{p0} pool(s) protected'**
  String auditCheckPoolSProtected(Object p0);

  /// No description provided for @auditCheckZfsPoolCapacityHeadroom80.
  ///
  /// In en, this message translates to:
  /// **'ZFS Pool Capacity Headroom (< 80%)'**
  String get auditCheckZfsPoolCapacityHeadroom80;

  /// No description provided for @auditCheckHealthy.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get auditCheckHealthy;

  /// No description provided for @auditCheckRecommendedKeepZfsPoolUsage.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Keep ZFS pool usage below 80% to avoid fragmentation & write slowdown'**
  String get auditCheckRecommendedKeepZfsPoolUsage;

  /// No description provided for @auditCheckPoolsOver80.
  ///
  /// In en, this message translates to:
  /// **'Pools over 80%: {p0}'**
  String auditCheckPoolsOver80(String p0);

  /// No description provided for @auditCheckAllStoragePoolsHaveHealthy.
  ///
  /// In en, this message translates to:
  /// **'All storage pools have healthy capacity headroom (< 80%)'**
  String get auditCheckAllStoragePoolsHaveHealthy;

  /// No description provided for @auditCheckScheduledZfsPoolScrub.
  ///
  /// In en, this message translates to:
  /// **'Scheduled ZFS Pool Scrub'**
  String get auditCheckScheduledZfsPoolScrub;

  /// No description provided for @auditCheckPools.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} pools'**
  String auditCheckPools(Object p0, Object p1);

  /// No description provided for @auditCheckRecommendedPeriodicScrubEnabledOn.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Periodic scrub enabled on every storage pool'**
  String get auditCheckRecommendedPeriodicScrubEnabledOn;

  /// No description provided for @auditCheckEnabledOnAllPoolS.
  ///
  /// In en, this message translates to:
  /// **'Enabled on all {p0} pool(s)'**
  String auditCheckEnabledOnAllPoolS(Object p0);

  /// No description provided for @auditCheckOnlyPoolSHaveA.
  ///
  /// In en, this message translates to:
  /// **'Only {p0}/{p1} pool(s) have a scrub schedule'**
  String auditCheckOnlyPoolSHaveA(Object p0, Object p1);

  /// No description provided for @auditCheckDriveThermalsZfsIO.
  ///
  /// In en, this message translates to:
  /// **'Drive Thermals & ZFS I/O Errors'**
  String get auditCheckDriveThermalsZfsIO;

  /// No description provided for @auditCheck0Issues.
  ///
  /// In en, this message translates to:
  /// **'0 issues'**
  String get auditCheck0Issues;

  /// No description provided for @auditCheckIssueS.
  ///
  /// In en, this message translates to:
  /// **'{p0} issue(s)'**
  String auditCheckIssueS(Object p0);

  /// No description provided for @auditCheckRecommendedDriveTemperatures50C.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Drive temperatures < 50°C and zero ZFS read/write/checksum errors'**
  String get auditCheckRecommendedDriveTemperatures50C;

  /// No description provided for @auditCheckAllDrivesCoolWith0.
  ///
  /// In en, this message translates to:
  /// **'All drives cool with 0 I/O errors'**
  String get auditCheckAllDrivesCoolWith0;

  /// No description provided for @auditCheckEncryptedDatasetKeyBackup.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Dataset Key Backup'**
  String get auditCheckEncryptedDatasetKeyBackup;

  /// No description provided for @auditCheckEncrypted.
  ///
  /// In en, this message translates to:
  /// **'{p0} encrypted'**
  String auditCheckEncrypted(Object p0);

  /// No description provided for @auditCheckReminderExportStoreZfsEncryption.
  ///
  /// In en, this message translates to:
  /// **'Reminder: Export & store ZFS encryption keys offline via Config Vault'**
  String get auditCheckReminderExportStoreZfsEncryption;

  /// No description provided for @auditCheckDetectedEncryptedDatasetSKeep.
  ///
  /// In en, this message translates to:
  /// **'Detected {p0} encrypted dataset(s); keep an offline key backup'**
  String auditCheckDetectedEncryptedDatasetSKeep(Object p0);

  /// No description provided for @auditCheckSharedSpaceAutoSnapshotCoverage.
  ///
  /// In en, this message translates to:
  /// **'Shared Space Auto-Snapshot Coverage'**
  String get auditCheckSharedSpaceAutoSnapshotCoverage;

  /// No description provided for @auditCheckUncovered.
  ///
  /// In en, this message translates to:
  /// **'{p0} uncovered'**
  String auditCheckUncovered(Object p0);

  /// No description provided for @auditCheckActive.
  ///
  /// In en, this message translates to:
  /// **'{p0} active'**
  String auditCheckActive(Object p0);

  /// No description provided for @auditCheckRecommendedEverySmbBackedDataset.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Every SMB-backed dataset covered by a periodic snapshot schedule'**
  String get auditCheckRecommendedEverySmbBackedDataset;

  /// No description provided for @auditCheckSharedDatasetsWithoutSnapshotSchedul.
  ///
  /// In en, this message translates to:
  /// **'Shared datasets without snapshot schedule: {p0}'**
  String auditCheckSharedDatasetsWithoutSnapshotSchedul(String p0);

  /// No description provided for @auditCheckAllSharedDatasetsCoveredSchedule.
  ///
  /// In en, this message translates to:
  /// **'All shared datasets covered ({p0} schedule(s))'**
  String auditCheckAllSharedDatasetsCoveredSchedule(Object p0);

  /// No description provided for @auditCheckNoAutomaticSnapshotSchedulesConfigur.
  ///
  /// In en, this message translates to:
  /// **'No automatic snapshot schedules configured'**
  String get auditCheckNoAutomaticSnapshotSchedulesConfigur;

  /// No description provided for @auditCheckZfsReplicationCloudSyncJobs.
  ///
  /// In en, this message translates to:
  /// **'ZFS Replication & Cloud Sync Jobs'**
  String get auditCheckZfsReplicationCloudSyncJobs;

  /// No description provided for @auditCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'{p0} failed'**
  String auditCheckFailed(Object p0);

  /// No description provided for @auditCheckRecommendedKeepOffsiteReplicationClo.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Keep offsite replication & cloud sync tasks passing'**
  String get auditCheckRecommendedKeepOffsiteReplicationClo;

  /// No description provided for @auditCheckUpsBatteryPowerProtection.
  ///
  /// In en, this message translates to:
  /// **'UPS Battery Power Protection'**
  String get auditCheckUpsBatteryPowerProtection;

  /// No description provided for @auditCheckNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get auditCheckNotSet;

  /// No description provided for @auditCheckRecommendedConfigureUpsForClean.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Configure UPS for clean shutdown during power outages'**
  String get auditCheckRecommendedConfigureUpsForClean;

  /// No description provided for @auditCheckUpsConfiguredActive.
  ///
  /// In en, this message translates to:
  /// **'UPS configured & active'**
  String get auditCheckUpsConfiguredActive;

  /// No description provided for @auditCheckNoUpsConfigured.
  ///
  /// In en, this message translates to:
  /// **'No UPS configured'**
  String get auditCheckNoUpsConfigured;

  /// No description provided for @auditCheckWebuiTlsCertificateValidity.
  ///
  /// In en, this message translates to:
  /// **'WebUI TLS Certificate Validity'**
  String get auditCheckWebuiTlsCertificateValidity;

  /// No description provided for @auditCheckExpiredDAgo.
  ///
  /// In en, this message translates to:
  /// **'Expired {p0}d ago'**
  String auditCheckExpiredDAgo(Object p0);

  /// No description provided for @auditCheckDLeft.
  ///
  /// In en, this message translates to:
  /// **'{p0}d left'**
  String auditCheckDLeft(Object p0);

  /// No description provided for @auditCheckRecommendedRenewTlsCertificateAt.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Renew TLS certificate at least 30 days before expiry (built-in certs do not auto-renew)'**
  String get auditCheckRecommendedRenewTlsCertificateAt;

  /// No description provided for @auditCheckCertificateExpiredDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'Certificate \"{p0}\" expired {p1} days ago'**
  String auditCheckCertificateExpiredDaysAgo(Object p0, Object p1);

  /// No description provided for @auditCheckCertificateValidForMoreDays.
  ///
  /// In en, this message translates to:
  /// **'Certificate \"{p0}\" valid for {p1} more days'**
  String auditCheckCertificateValidForMoreDays(Object p0, Object p1);

  /// No description provided for @auditCheckWebuiForceHttpHttpsRedirect.
  ///
  /// In en, this message translates to:
  /// **'WebUI Force HTTP -> HTTPS Redirect'**
  String get auditCheckWebuiForceHttpHttpsRedirect;

  /// No description provided for @auditCheckOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get auditCheckOff;

  /// No description provided for @auditCheckRecommendedEnableHttpHttpsRedirect.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Enable HTTP -> HTTPS redirect in System -> General Settings'**
  String get auditCheckRecommendedEnableHttpHttpsRedirect;

  /// No description provided for @auditCheckHttpsRedirectEnabled.
  ///
  /// In en, this message translates to:
  /// **'HTTPS redirect enabled'**
  String get auditCheckHttpsRedirectEnabled;

  /// No description provided for @auditCheckHttpHttpsRedirectIsDisabled.
  ///
  /// In en, this message translates to:
  /// **'HTTP -> HTTPS redirect is disabled'**
  String get auditCheckHttpHttpsRedirectIsDisabled;

  /// No description provided for @auditCheckAlertNotificationChannels.
  ///
  /// In en, this message translates to:
  /// **'Alert Notification Channels'**
  String get auditCheckAlertNotificationChannels;

  /// No description provided for @auditCheckNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get auditCheckNone;

  /// No description provided for @auditCheckRecommendedEnable1AlertService.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Enable >= 1 alert service (Email / Telegram / Webhook) so disk failures are never missed'**
  String get auditCheckRecommendedEnable1AlertService;

  /// No description provided for @auditCheckAlertNotificationServiceSActive.
  ///
  /// In en, this message translates to:
  /// **'{p0} alert notification service(s) active'**
  String auditCheckAlertNotificationServiceSActive(Object p0);

  /// No description provided for @auditCheckNoExternalAlertNotificationService.
  ///
  /// In en, this message translates to:
  /// **'No external alert notification service enabled'**
  String get auditCheckNoExternalAlertNotificationService;

  /// No description provided for @auditCheckSmbAnonymousGuestExposure.
  ///
  /// In en, this message translates to:
  /// **'SMB Anonymous Guest Exposure'**
  String get auditCheckSmbAnonymousGuestExposure;

  /// No description provided for @auditCheckGuestOpen.
  ///
  /// In en, this message translates to:
  /// **'{p0} guest-open'**
  String auditCheckGuestOpen(Object p0);

  /// No description provided for @auditCheckLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get auditCheckLocked;

  /// No description provided for @auditCheckRecommendedDisableGuestAccessOn.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Disable Guest Access on private SMB shares'**
  String get auditCheckRecommendedDisableGuestAccessOn;

  /// No description provided for @auditCheckGuestAccessibleSmbShares.
  ///
  /// In en, this message translates to:
  /// **'Guest-accessible SMB shares: {p0}'**
  String auditCheckGuestAccessibleSmbShares(String p0);

  /// No description provided for @auditCheckAllSmbSharesRequireAuthentication.
  ///
  /// In en, this message translates to:
  /// **'All SMB shares require authentication'**
  String get auditCheckAllSmbSharesRequireAuthentication;

  /// No description provided for @auditCheckUnrestrictedNfsExports.
  ///
  /// In en, this message translates to:
  /// **'Unrestricted NFS Exports'**
  String get auditCheckUnrestrictedNfsExports;

  /// No description provided for @auditCheckUnrestricted.
  ///
  /// In en, this message translates to:
  /// **'{p0} unrestricted'**
  String auditCheckUnrestricted(Object p0);

  /// No description provided for @auditCheckRecommendedRestrictNfsExportsBy.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Restrict NFS exports by authorized networks or hosts'**
  String get auditCheckRecommendedRestrictNfsExportsBy;

  /// No description provided for @auditCheckNfsExportsWithNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'NFS exports with no network/host restriction: {p0}'**
  String auditCheckNfsExportsWithNoNetwork(String p0);

  /// No description provided for @auditCheckAdminTwoFactorAuth2fa.
  ///
  /// In en, this message translates to:
  /// **'Admin Two-Factor Auth (2FA)'**
  String get auditCheckAdminTwoFactorAuth2fa;

  /// No description provided for @auditCheckDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get auditCheckDisabled;

  /// No description provided for @auditCheckRecommendedEnableGlobal2faTotp.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Enable global 2FA (TOTP) for administrators'**
  String get auditCheckRecommendedEnableGlobal2faTotp;

  /// No description provided for @auditCheckEnabledGloballyOnTruenas.
  ///
  /// In en, this message translates to:
  /// **'Enabled globally on TrueNAS'**
  String get auditCheckEnabledGloballyOnTruenas;

  /// No description provided for @auditCheckDisabledEnableInSystemOps.
  ///
  /// In en, this message translates to:
  /// **'Disabled (enable in System > 2FA & TLS)'**
  String get auditCheckDisabledEnableInSystemOps;

  /// No description provided for @auditCheckSshKeyOnlyNoRoot.
  ///
  /// In en, this message translates to:
  /// **'SSH Key-Only & No-Root Hardening'**
  String get auditCheckSshKeyOnlyNoRoot;

  /// No description provided for @auditCheckNeedsHardening.
  ///
  /// In en, this message translates to:
  /// **'{p0} items need hardening'**
  String auditCheckNeedsHardening(String p0);

  /// No description provided for @auditCheckHardened.
  ///
  /// In en, this message translates to:
  /// **'Hardened'**
  String get auditCheckHardened;

  /// No description provided for @auditCheckRecommendedDisableSshPasswordAuth.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Disable SSH password auth & direct root login (keys only)'**
  String get auditCheckRecommendedDisableSshPasswordAuth;

  /// No description provided for @auditCheckSshPasswordAuthRootLogin.
  ///
  /// In en, this message translates to:
  /// **'SSH password auth & root login disabled'**
  String get auditCheckSshPasswordAuthRootLogin;

  /// No description provided for @auditCheckOfficialTruenasUpdates.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Updates'**
  String get auditCheckOfficialTruenasUpdates;

  /// No description provided for @auditCheckChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get auditCheckChecking;

  /// No description provided for @auditCheckUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get auditCheckUpToDate;

  /// No description provided for @auditCheckRecommendedKeepTruenasOnThe.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Keep TrueNAS on the latest official stable release'**
  String get auditCheckRecommendedKeepTruenasOnThe;

  /// No description provided for @auditCheckUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available: {p0}'**
  String auditCheckUpdateAvailable(Object p0);

  /// No description provided for @auditCheckCheckingForOfficialUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for official updates…'**
  String get auditCheckCheckingForOfficialUpdates;

  /// No description provided for @auditCheckDockerAppsHealthImagePinning.
  ///
  /// In en, this message translates to:
  /// **'Docker Apps Health & Image Pinning'**
  String get auditCheckDockerAppsHealthImagePinning;

  /// No description provided for @auditCheckCrashed.
  ///
  /// In en, this message translates to:
  /// **'{p0} crashed'**
  String auditCheckCrashed(Object p0);

  /// No description provided for @auditCheckLatest.
  ///
  /// In en, this message translates to:
  /// **'{p0} :latest'**
  String auditCheckLatest(Object p0);

  /// No description provided for @auditCheckRecommendedZeroCrashedContainersAnd.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Zero CRASHED containers and pinned image tags instead of :latest in custom Compose apps'**
  String get auditCheckRecommendedZeroCrashedContainersAnd;

  /// No description provided for @auditCheckAllAppsHealthyWithPinned.
  ///
  /// In en, this message translates to:
  /// **'All {p0} apps healthy with pinned tags'**
  String auditCheckAllAppsHealthyWithPinned(Object p0);

  /// No description provided for @auditCheckAppRuntimeImagePinningFinding.
  ///
  /// In en, this message translates to:
  /// **'{p0} app runtime / image-pinning finding(s)'**
  String auditCheckAppRuntimeImagePinningFinding(Object p0);

  /// No description provided for @auditCheckKvmVirtualMachinesHealth.
  ///
  /// In en, this message translates to:
  /// **'KVM Virtual Machines Health'**
  String get auditCheckKvmVirtualMachinesHealth;

  /// No description provided for @auditCheckError.
  ///
  /// In en, this message translates to:
  /// **'{p0} error'**
  String auditCheckError(Object p0);

  /// No description provided for @auditCheckRecommendedReviewVmsReportingError.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Review VMs reporting ERROR (often PCIe/USB passthrough changes on stopped VMs)'**
  String get auditCheckRecommendedReviewVmsReportingError;

  /// No description provided for @auditCheckVmsReportingError.
  ///
  /// In en, this message translates to:
  /// **'VMs reporting ERROR: {p0}'**
  String auditCheckVmsReportingError(String p0);

  /// No description provided for @auditCheckAllVmsNormal.
  ///
  /// In en, this message translates to:
  /// **'All {p0} VMs normal'**
  String auditCheckAllVmsNormal(Object p0);

  /// No description provided for @auditCheckPhysicalNicLinkSpeed.
  ///
  /// In en, this message translates to:
  /// **'Physical NIC Link Speed'**
  String get auditCheckPhysicalNicLinkSpeed;

  /// No description provided for @auditCheckFullSpeed.
  ///
  /// In en, this message translates to:
  /// **'Full speed'**
  String get auditCheckFullSpeed;

  /// No description provided for @auditCheckRecommendedEnsurePhysicalNicsAre.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Ensure physical NICs are not downgraded to 100Mbps/10Mbps due to cabling'**
  String get auditCheckRecommendedEnsurePhysicalNicsAre;

  /// No description provided for @auditCheckPotentialLinkSpeedDowngrade.
  ///
  /// In en, this message translates to:
  /// **'Potential link-speed downgrade: {p0}'**
  String auditCheckPotentialLinkSpeedDowngrade(String p0);

  /// No description provided for @auditCheckActivePhysicalInterfacesNegotiatingN.
  ///
  /// In en, this message translates to:
  /// **'Active physical interfaces negotiating normally'**
  String get auditCheckActivePhysicalInterfacesNegotiatingN;

  /// No description provided for @auditCheckEncryptedRemoteAccessEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Remote Access Endpoint'**
  String get auditCheckEncryptedRemoteAccessEndpoint;

  /// No description provided for @auditCheckBound.
  ///
  /// In en, this message translates to:
  /// **'Bound'**
  String get auditCheckBound;

  /// No description provided for @auditCheckDetected.
  ///
  /// In en, this message translates to:
  /// **'Detected'**
  String get auditCheckDetected;

  /// No description provided for @auditCheckRecommendedBindAVpnIp.
  ///
  /// In en, this message translates to:
  /// **'Recommended: Bind a VPN IP or domain (Tailscale / ZeroTier / WireGuard / DDNS)'**
  String get auditCheckRecommendedBindAVpnIp;

  /// No description provided for @auditCheckDetectedOnNasBindRemote.
  ///
  /// In en, this message translates to:
  /// **'Detected on NAS ({p0}) — bind remote address in PoolDeck'**
  String auditCheckDetectedOnNasBindRemote(String p0);

  /// No description provided for @auditCheckNotConfiguredYet.
  ///
  /// In en, this message translates to:
  /// **'Not configured yet'**
  String get auditCheckNotConfiguredYet;

  /// No description provided for @auditCheckSmbFileSharingService.
  ///
  /// In en, this message translates to:
  /// **'SMB File Sharing Service'**
  String get auditCheckSmbFileSharingService;

  /// No description provided for @auditCheckStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get auditCheckStopped;

  /// No description provided for @auditCheckRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get auditCheckRunning;

  /// No description provided for @auditCheckRecommendedRunningWhenSmbShares.
  ///
  /// In en, this message translates to:
  /// **'Recommended: RUNNING when SMB shares exist'**
  String get auditCheckRecommendedRunningWhenSmbShares;

  /// No description provided for @auditCheckUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get auditCheckUnknown;

  /// No description provided for @opsPlanEnableAutoTrim.
  ///
  /// In en, this message translates to:
  /// **'Enable Auto-TRIM on \"{p0}\"'**
  String opsPlanEnableAutoTrim(Object p0);

  /// No description provided for @opsPlanDisableAutoTrim.
  ///
  /// In en, this message translates to:
  /// **'Disable Auto-TRIM on \"{p0}\"'**
  String opsPlanDisableAutoTrim(Object p0);

  /// No description provided for @opsPlanUnlockSummaryPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Loads the encryption passphrase into TrueNAS RAM and mounts the dataset. Your secret is never stored locally.'**
  String get opsPlanUnlockSummaryPassphrase;

  /// No description provided for @opsPlanUnlockSummaryHexKey.
  ///
  /// In en, this message translates to:
  /// **'Loads the encryption hex key into TrueNAS RAM and mounts the dataset. Your secret is never stored locally.'**
  String get opsPlanUnlockSummaryHexKey;

  /// No description provided for @opsPlanLockDatasetWarning.
  ///
  /// In en, this message translates to:
  /// **'Ensure no containers or clients are actively writing to this dataset before locking.'**
  String get opsPlanLockDatasetWarning;

  /// No description provided for @opsPlanStartServiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Start Service \"{p0}\"'**
  String opsPlanStartServiceTitle(Object p0);

  /// No description provided for @opsPlanStopServiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop Service \"{p0}\"'**
  String opsPlanStopServiceTitle(Object p0);

  /// No description provided for @sharePlanProtectedDatasetAclWarning.
  ///
  /// In en, this message translates to:
  /// **'Underlying dataset has complex ACL protection: only SMB share parameters are updated; filesystem ACLs stay untouched.'**
  String get sharePlanProtectedDatasetAclWarning;

  /// No description provided for @sharePlanGuestOkWarning.
  ///
  /// In en, this message translates to:
  /// **'Note: Enabling anonymous guest access (guestok) allows passwordless LAN access; recommended only for read-only public folders.'**
  String get sharePlanGuestOkWarning;

  /// No description provided for @sharePlanUpdateUserSummaryWithSsh.
  ///
  /// In en, this message translates to:
  /// **'Updates profile, email, SSH public key, shell, SMB access, and group memberships. (SSH key satisfies passwordless anti-lockout requirements.)'**
  String get sharePlanUpdateUserSummaryWithSsh;

  /// No description provided for @sharePlanUpdateUserSummaryBasic.
  ///
  /// In en, this message translates to:
  /// **'Updates profile, email, SSH public key, shell, SMB access, and group memberships.'**
  String get sharePlanUpdateUserSummaryBasic;

  /// No description provided for @vmPlanActionStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Start VM \"{p0}\"'**
  String vmPlanActionStartTitle(Object p0);

  /// No description provided for @vmPlanActionStopTitle.
  ///
  /// In en, this message translates to:
  /// **'Graceful Shutdown (ACPI) \"{p0}\"'**
  String vmPlanActionStopTitle(Object p0);

  /// No description provided for @vmPlanActionRestartTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart VM \"{p0}\"'**
  String vmPlanActionRestartTitle(Object p0);

  /// No description provided for @vmPlanActionPoweroffTitle.
  ///
  /// In en, this message translates to:
  /// **'Force Power Off \"{p0}\"'**
  String vmPlanActionPoweroffTitle(Object p0);

  /// No description provided for @vmPlanActionGenericTitle.
  ///
  /// In en, this message translates to:
  /// **'{p0} \"{p1}\"'**
  String vmPlanActionGenericTitle(Object p0, Object p1);

  /// No description provided for @vmPlanActionStartStep.
  ///
  /// In en, this message translates to:
  /// **'Start VM #{p0}'**
  String vmPlanActionStartStep(Object p0);

  /// No description provided for @vmPlanActionStopStep.
  ///
  /// In en, this message translates to:
  /// **'Graceful Shutdown (ACPI) #{p0}'**
  String vmPlanActionStopStep(Object p0);

  /// No description provided for @vmPlanActionRestartStep.
  ///
  /// In en, this message translates to:
  /// **'Restart VM #{p0}'**
  String vmPlanActionRestartStep(Object p0);

  /// No description provided for @vmPlanActionPoweroffStep.
  ///
  /// In en, this message translates to:
  /// **'Force Power Off #{p0}'**
  String vmPlanActionPoweroffStep(Object p0);

  /// No description provided for @vmPlanActionGenericStep.
  ///
  /// In en, this message translates to:
  /// **'{p0} #{p1}'**
  String vmPlanActionGenericStep(Object p0, Object p1);

  /// No description provided for @vmPlanActionStartSummary.
  ///
  /// In en, this message translates to:
  /// **'Sends Start VM command to \"{p0}\".'**
  String vmPlanActionStartSummary(Object p0);

  /// No description provided for @vmPlanActionStopSummary.
  ///
  /// In en, this message translates to:
  /// **'Sends Graceful Shutdown (ACPI) command to \"{p0}\".'**
  String vmPlanActionStopSummary(Object p0);

  /// No description provided for @vmPlanActionRestartSummary.
  ///
  /// In en, this message translates to:
  /// **'Sends Restart VM command to \"{p0}\".'**
  String vmPlanActionRestartSummary(Object p0);

  /// No description provided for @vmPlanUpdateSummary.
  ///
  /// In en, this message translates to:
  /// **'Updates VM CPU, memory, bootloader, and autostart settings.'**
  String get vmPlanUpdateSummary;

  /// No description provided for @vmPlanCreateSummaryWithDevs.
  ///
  /// In en, this message translates to:
  /// **'Creates KVM VM \"{p0}\" with {p1} initial device(s).'**
  String vmPlanCreateSummaryWithDevs(Object p0, Object p1);

  /// No description provided for @vmPlanCreateSummaryNoDevs.
  ///
  /// In en, this message translates to:
  /// **'Creates KVM VM \"{p0}\".'**
  String vmPlanCreateSummaryNoDevs(Object p0);

  /// No description provided for @auditCheckUnconfigured.
  ///
  /// In en, this message translates to:
  /// **'Unconfigured'**
  String get auditCheckUnconfigured;

  /// No description provided for @auditCheckCleared.
  ///
  /// In en, this message translates to:
  /// **'Cleared'**
  String get auditCheckCleared;

  /// No description provided for @auditCheckSshWeakPasswordOnly.
  ///
  /// In en, this message translates to:
  /// **'Password auth enabled'**
  String get auditCheckSshWeakPasswordOnly;

  /// No description provided for @auditCheckSshWeakRootOnly.
  ///
  /// In en, this message translates to:
  /// **'Root SSH login enabled'**
  String get auditCheckSshWeakRootOnly;

  /// No description provided for @auditCheckSshWeakBoth.
  ///
  /// In en, this message translates to:
  /// **'Password auth enabled; Root SSH login enabled'**
  String get auditCheckSshWeakBoth;

  /// No description provided for @opsPlanSshAntiLockoutWarning.
  ///
  /// In en, this message translates to:
  /// **'Anti-lockout warning: Current admin account has no SSH public key configured. Disabling password auth will lock out SSH login!'**
  String get opsPlanSshAntiLockoutWarning;

  /// No description provided for @opsPlanSshSummaryPwdOnFwdOn.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} • Password Auth: Enabled • TCP Forwarding: Enabled'**
  String opsPlanSshSummaryPwdOnFwdOn(Object p0);

  /// No description provided for @opsPlanSshSummaryPwdOnFwdOff.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} • Password Auth: Enabled • TCP Forwarding: Disabled'**
  String opsPlanSshSummaryPwdOnFwdOff(Object p0);

  /// No description provided for @opsPlanSshSummaryPwdOffFwdOn.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} • Password Auth: Disabled • TCP Forwarding: Enabled'**
  String opsPlanSshSummaryPwdOffFwdOn(Object p0);

  /// No description provided for @opsPlanSshSummaryPwdOffFwdOff.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} • Password Auth: Disabled • TCP Forwarding: Disabled'**
  String opsPlanSshSummaryPwdOffFwdOff(Object p0);

  /// No description provided for @opsPlanSelfSignedCertSummaryActivate.
  ///
  /// In en, this message translates to:
  /// **'Locally generates a {p0}-day ECDSA P-256 self-signed X.509 v3 certificate, imports it via CERTIFICATE_CREATE_IMPORTED, and activates it for TrueNAS WebUI.'**
  String opsPlanSelfSignedCertSummaryActivate(Object p0);

  /// No description provided for @opsPlanSelfSignedCertSummaryImportOnly.
  ///
  /// In en, this message translates to:
  /// **'Locally generates a {p0}-day ECDSA P-256 self-signed X.509 v3 certificate and imports it via CERTIFICATE_CREATE_IMPORTED.'**
  String opsPlanSelfSignedCertSummaryImportOnly(Object p0);

  /// No description provided for @auditCheckAppCrashedDetail.
  ///
  /// In en, this message translates to:
  /// **'Crashed: {p0}'**
  String auditCheckAppCrashedDetail(Object p0);

  /// No description provided for @auditCheckAppLatestDetail.
  ///
  /// In en, this message translates to:
  /// **'Unpinned :latest image: {p0}'**
  String auditCheckAppLatestDetail(Object p0);

  /// No description provided for @guardrailReasonSpecialVdev.
  ///
  /// In en, this message translates to:
  /// **'Contains ZFS SPECIAL metadata vdev'**
  String get guardrailReasonSpecialVdev;

  /// No description provided for @guardrailReasonDedupVdev.
  ///
  /// In en, this message translates to:
  /// **'Contains ZFS DEDUP vdev'**
  String get guardrailReasonDedupVdev;

  /// No description provided for @guardrailReasonDraidTopology.
  ///
  /// In en, this message translates to:
  /// **'Uses advanced dRAID topology ({p0})'**
  String guardrailReasonDraidTopology(Object p0);

  /// No description provided for @guardrailReasonMixedDataVdevs.
  ///
  /// In en, this message translates to:
  /// **'Mixed data vdev types detected ({p0})'**
  String guardrailReasonMixedDataVdevs(Object p0);

  /// No description provided for @guardrailReasonBlockZvol.
  ///
  /// In en, this message translates to:
  /// **'Block storage volume (ZVOL) — manage in Storage or VM settings'**
  String get guardrailReasonBlockZvol;

  /// No description provided for @guardrailReasonSystemInternal.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS internal system dataset (e.g. ix-apps / .system) — read-only protected'**
  String get guardrailReasonSystemInternal;

  /// No description provided for @guardrailReasonEncryptedLocked.
  ///
  /// In en, this message translates to:
  /// **'Encrypted dataset is currently locked'**
  String get guardrailReasonEncryptedLocked;

  /// No description provided for @guardrailReasonPosixAcl.
  ///
  /// In en, this message translates to:
  /// **'Uses POSIX/Linux permissions (commonly app or system data) — manage in native TrueNAS WebUI'**
  String get guardrailReasonPosixAcl;

  /// No description provided for @guardrailReasonComplexAceCount.
  ///
  /// In en, this message translates to:
  /// **'Contains {p0} custom ACL entries (exceeds simplified matrix)'**
  String guardrailReasonComplexAceCount(Object p0);

  /// No description provided for @guardrailReasonDenyAce.
  ///
  /// In en, this message translates to:
  /// **'Contains explicit DENY ACL rule'**
  String get guardrailReasonDenyAce;

  /// No description provided for @guardrailReasonCustomInheritance.
  ///
  /// In en, this message translates to:
  /// **'Contains custom NFSv4 inheritance flags'**
  String get guardrailReasonCustomInheritance;

  /// No description provided for @guardrailReasonExternalDirIdentity.
  ///
  /// In en, this message translates to:
  /// **'References external AD/LDAP identity ({p0})'**
  String guardrailReasonExternalDirIdentity(Object p0);

  /// No description provided for @guardrailReasonDirServiceUid.
  ///
  /// In en, this message translates to:
  /// **'References directory-service UID/GID ({p0})'**
  String guardrailReasonDirServiceUid(Object p0);

  /// No description provided for @guardrailReasonExternalServiceGroupApps.
  ///
  /// In en, this message translates to:
  /// **'Contains custom/service group ACL (apps (GID 568)) — protected to avoid breaking apps or shares'**
  String get guardrailReasonExternalServiceGroupApps;

  /// No description provided for @guardrailReasonExternalServiceGroupGid.
  ///
  /// In en, this message translates to:
  /// **'Contains custom/service group ACL (GID {p0}) — protected to avoid breaking apps or shares'**
  String guardrailReasonExternalServiceGroupGid(Object p0);

  /// No description provided for @guardrailReasonExternalServiceUserApps.
  ///
  /// In en, this message translates to:
  /// **'Contains service or non-family user ACL (apps (UID 568)) — protected to avoid breaking apps'**
  String get guardrailReasonExternalServiceUserApps;

  /// No description provided for @guardrailReasonExternalServiceUserUid.
  ///
  /// In en, this message translates to:
  /// **'Contains service or non-family user ACL (UID {p0}) — protected to avoid breaking apps'**
  String guardrailReasonExternalServiceUserUid(Object p0);

  /// No description provided for @guardrailReasonInvalidMntPath.
  ///
  /// In en, this message translates to:
  /// **'Host mount path must reside under /mnt/<pool>/... and cannot contain \"..\".'**
  String get guardrailReasonInvalidMntPath;

  /// No description provided for @authErrInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Incorrect username or password. Please check your credentials and try again.'**
  String get authErrInvalidCredentials;

  /// No description provided for @authErrApiKeyRejected.
  ///
  /// In en, this message translates to:
  /// **'API key was rejected by TrueNAS. Verify the key is active and valid.'**
  String get authErrApiKeyRejected;

  /// No description provided for @authErrUnsupportedVersion.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS {p0} does not expose a compatible /api/current JSON-RPC interface. Upgrading to TrueNAS 25.10 or newer is recommended.'**
  String authErrUnsupportedVersion(Object p0);

  /// No description provided for @authErrUnsupportedNoEndpoint.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS JSON-RPC endpoint (/api/current) was not found. Check the address or upgrade to TrueNAS 25.10 or newer.'**
  String get authErrUnsupportedNoEndpoint;

  /// No description provided for @authErrPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Permission denied by TrueNAS for this account.'**
  String get authErrPermissionDenied;

  /// No description provided for @authErrConnectionRefused.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to TrueNAS (connection refused). Check IP, port, and TLS setting.'**
  String get authErrConnectionRefused;

  /// No description provided for @authErrNetworkTimeout.
  ///
  /// In en, this message translates to:
  /// **'Connection to TrueNAS timed out. Check your LAN or remote tunnel.'**
  String get authErrNetworkTimeout;

  /// No description provided for @authErrHostLookupFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not resolve hostname. Try entering the LAN IP address directly.'**
  String get authErrHostLookupFailed;

  /// No description provided for @authErrTlsHandshakeFailed.
  ///
  /// In en, this message translates to:
  /// **'TLS handshake failed. If this port does not use HTTPS, turn off TLS (WSS).'**
  String get authErrTlsHandshakeFailed;

  /// No description provided for @authErrNoSavedApiKey.
  ///
  /// In en, this message translates to:
  /// **'No saved API key for this server (e.g. Read-Only password session). Enter your password below to reconnect.'**
  String get authErrNoSavedApiKey;

  /// No description provided for @authErrUnknownFallback.
  ///
  /// In en, this message translates to:
  /// **'Connection failed.'**
  String get authErrUnknownFallback;

  /// No description provided for @valErrPoolNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Pool name cannot be empty.'**
  String get valErrPoolNameEmpty;

  /// No description provided for @valErrPoolNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Pool name must start with a letter and contain only letters, digits, \"_\", \"-\", or \".\".'**
  String get valErrPoolNameInvalid;

  /// No description provided for @valErrPoolDisksInsufficient.
  ///
  /// In en, this message translates to:
  /// **'Select more drives for the chosen redundancy level.'**
  String get valErrPoolDisksInsufficient;

  /// No description provided for @valErrPoolDisksInsufficientDetail.
  ///
  /// In en, this message translates to:
  /// **'Select more drives for the chosen redundancy level ({p0}).'**
  String valErrPoolDisksInsufficientDetail(Object p0);

  /// No description provided for @valErrSpaceNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Space name cannot be empty.'**
  String get valErrSpaceNameEmpty;

  /// No description provided for @valErrSpaceNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use English letters, numbers, spaces, \"-\", \"_\", or \".\" (start with a letter or number).'**
  String get valErrSpaceNameInvalid;

  /// No description provided for @valErrSpaceNameDuplicate.
  ///
  /// In en, this message translates to:
  /// **'A shared space named \"{p0}\" already exists.'**
  String valErrSpaceNameDuplicate(Object p0);

  /// No description provided for @valErrAppNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'App name cannot be empty.'**
  String get valErrAppNameEmpty;

  /// No description provided for @valErrAppNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'App name must use lowercase letters, numbers, and hyphens, starting with a letter.'**
  String get valErrAppNameInvalid;

  /// No description provided for @valErrHostPortInvalid.
  ///
  /// In en, this message translates to:
  /// **'Host port must be between 1024 and 65535.'**
  String get valErrHostPortInvalid;

  /// No description provided for @valErrHostPortInUse.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} is already used by another TrueNAS app.'**
  String valErrHostPortInUse(Object p0);

  /// No description provided for @valErrMountPathInvalid.
  ///
  /// In en, this message translates to:
  /// **'Storage path must start with /mnt/.'**
  String get valErrMountPathInvalid;

  /// No description provided for @valErrTailscaleKeyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Paste a valid Tailscale Auth Key starting with tskey-auth-.'**
  String get valErrTailscaleKeyInvalid;

  /// No description provided for @valErrZerotierIdInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a 16-character hexadecimal ZeroTier Network ID.'**
  String get valErrZerotierIdInvalid;

  /// No description provided for @valErrUsernameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Username must be lowercase English letters, digits, \"_\" or \"-\".'**
  String get valErrUsernameInvalid;

  /// No description provided for @valErrPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters.'**
  String get valErrPasswordTooShort;

  /// No description provided for @valErrPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get valErrPasswordMismatch;

  /// No description provided for @valErrInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'URL must start with http:// or https://.'**
  String get valErrInvalidUrl;

  /// No description provided for @poolTopoDefault.
  ///
  /// In en, this message translates to:
  /// **'ZFS Pool'**
  String get poolTopoDefault;

  /// No description provided for @poolTopoMultiMirror.
  ///
  /// In en, this message translates to:
  /// **'Multi-way Mirror ({p0} drives)'**
  String poolTopoMultiMirror(Object p0);

  /// No description provided for @poolTopoDualMirror.
  ///
  /// In en, this message translates to:
  /// **'Mirrored Protection ({p0} drives)'**
  String poolTopoDualMirror(Object p0);

  /// No description provided for @poolTopoRaidz1.
  ///
  /// In en, this message translates to:
  /// **'1-Drive Redundancy ({p0} drives)'**
  String poolTopoRaidz1(Object p0);

  /// No description provided for @poolTopoRaidz2.
  ///
  /// In en, this message translates to:
  /// **'2-Drive Redundancy ({p0} drives)'**
  String poolTopoRaidz2(Object p0);

  /// No description provided for @poolTopoRaidz3.
  ///
  /// In en, this message translates to:
  /// **'3-Drive Redundancy ({p0} drives)'**
  String poolTopoRaidz3(Object p0);

  /// No description provided for @poolTopoStripe.
  ///
  /// In en, this message translates to:
  /// **'No Redundancy ({p0} drives)'**
  String poolTopoStripe(Object p0);

  /// No description provided for @poolTopoMixed.
  ///
  /// In en, this message translates to:
  /// **'Mixed Array ({p0} drives)'**
  String poolTopoMixed(Object p0);

  /// No description provided for @poolTopoExtraSpecial.
  ///
  /// In en, this message translates to:
  /// **'+ {p0} Metadata (CRITICAL)'**
  String poolTopoExtraSpecial(Object p0);

  /// No description provided for @poolTopoExtraDedup.
  ///
  /// In en, this message translates to:
  /// **'+ {p0} Dedup (CRITICAL)'**
  String poolTopoExtraDedup(Object p0);

  /// No description provided for @poolTopoExtraCache.
  ///
  /// In en, this message translates to:
  /// **'+ {p0} read cache (L2ARC)'**
  String poolTopoExtraCache(Object p0);

  /// No description provided for @poolTopoExtraLog.
  ///
  /// In en, this message translates to:
  /// **'+ {p0} write log (SLOG)'**
  String poolTopoExtraLog(Object p0);

  /// No description provided for @poolTopoExtraSpare.
  ///
  /// In en, this message translates to:
  /// **'+ {p0} spare'**
  String poolTopoExtraSpare(Object p0);

  /// No description provided for @smartModeShortTitle.
  ///
  /// In en, this message translates to:
  /// **'Short Self-Test'**
  String get smartModeShortTitle;

  /// No description provided for @smartModeLongTitle.
  ///
  /// In en, this message translates to:
  /// **'Long Self-Test'**
  String get smartModeLongTitle;

  /// No description provided for @smartModeConveyanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Conveyance Test'**
  String get smartModeConveyanceTitle;

  /// No description provided for @smartModeShortBadge.
  ///
  /// In en, this message translates to:
  /// **'SHORT'**
  String get smartModeShortBadge;

  /// No description provided for @smartModeLongBadge.
  ///
  /// In en, this message translates to:
  /// **'LONG'**
  String get smartModeLongBadge;

  /// No description provided for @smartModeConveyanceBadge.
  ///
  /// In en, this message translates to:
  /// **'CONVEYANCE'**
  String get smartModeConveyanceBadge;

  /// No description provided for @smartModeShortDesc.
  ///
  /// In en, this message translates to:
  /// **'2–5 minutes. Quick electrical & mechanical health check; recommended weekly.'**
  String get smartModeShortDesc;

  /// No description provided for @smartModeLongDesc.
  ///
  /// In en, this message translates to:
  /// **'Hours-long full surface scan for latent bad sectors; recommended monthly offset from Scrub.'**
  String get smartModeLongDesc;

  /// No description provided for @smartModeConveyanceDesc.
  ///
  /// In en, this message translates to:
  /// **'5–15 minutes. Detects shipping damage on new ATA/SATA HDDs (automatically skips NVMe/USB).'**
  String get smartModeConveyanceDesc;

  /// No description provided for @smartScopeAllDisks.
  ///
  /// In en, this message translates to:
  /// **'All compatible drives (excl. USB)'**
  String get smartScopeAllDisks;

  /// No description provided for @smartScopeAllHddOnly.
  ///
  /// In en, this message translates to:
  /// **'Mechanical HDDs only (skip SSD/NVMe)'**
  String get smartScopeAllHddOnly;

  /// No description provided for @smartScopeSelectedSerials.
  ///
  /// In en, this message translates to:
  /// **'Specific drives by serial (drift-proof)'**
  String get smartScopeSelectedSerials;

  /// No description provided for @smartTargetAllShort.
  ///
  /// In en, this message translates to:
  /// **'All compatible disks'**
  String get smartTargetAllShort;

  /// No description provided for @smartTargetHddShort.
  ///
  /// In en, this message translates to:
  /// **'HDDs only'**
  String get smartTargetHddShort;

  /// No description provided for @smartTargetSelectedEmpty.
  ///
  /// In en, this message translates to:
  /// **'Selected disks'**
  String get smartTargetSelectedEmpty;

  /// No description provided for @smartTargetSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} drive(s) ({p1})'**
  String smartTargetSelectedCount(Object p0, Object p1);

  /// No description provided for @diskHealthBadgeFaulted.
  ///
  /// In en, this message translates to:
  /// **'Faulted'**
  String get diskHealthBadgeFaulted;

  /// No description provided for @diskHealthBadgeSmartAlert.
  ///
  /// In en, this message translates to:
  /// **'SMART Alert'**
  String get diskHealthBadgeSmartAlert;

  /// No description provided for @diskHealthBadgeOverheat.
  ///
  /// In en, this message translates to:
  /// **'Overheat'**
  String get diskHealthBadgeOverheat;

  /// No description provided for @diskHealthBadgeDriveAlert.
  ///
  /// In en, this message translates to:
  /// **'Drive Alert'**
  String get diskHealthBadgeDriveAlert;

  /// No description provided for @diskHealthBadgeIoErrors.
  ///
  /// In en, this message translates to:
  /// **'I/O Errors'**
  String get diskHealthBadgeIoErrors;

  /// No description provided for @diskHealthBadgeAlert.
  ///
  /// In en, this message translates to:
  /// **'Alert'**
  String get diskHealthBadgeAlert;

  /// No description provided for @diskHealthBadgeWarm.
  ///
  /// In en, this message translates to:
  /// **'Warm'**
  String get diskHealthBadgeWarm;

  /// No description provided for @diskHealthBadgeHealthy.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get diskHealthBadgeHealthy;

  /// No description provided for @diskHealthHeadlineCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical drive anomaly detected — inspect and back up promptly'**
  String get diskHealthHeadlineCritical;

  /// No description provided for @diskHealthHeadlineAttention.
  ///
  /// In en, this message translates to:
  /// **'Drive telemetry requires attention'**
  String get diskHealthHeadlineAttention;

  /// No description provided for @diskHealthHeadlineHealthy.
  ///
  /// In en, this message translates to:
  /// **'Native health telemetry normal (no ZFS errors, overheat, or SMART alerts)'**
  String get diskHealthHeadlineHealthy;

  /// No description provided for @composeRiskPrivilegedTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Privileged container mode'**
  String get composeRiskPrivilegedTitle;

  /// No description provided for @composeRiskCapsTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Dangerous Linux kernel capabilities (cap_add)'**
  String get composeRiskCapsTitle;

  /// No description provided for @composeRiskHostNsTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Host namespace sharing (pid/ipc/uts: host)'**
  String get composeRiskHostNsTitle;

  /// No description provided for @composeRiskSecOptTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Kernel isolation disabled (seccomp/apparmor/systempaths: unconfined)'**
  String get composeRiskSecOptTitle;

  /// No description provided for @composeRiskDevicesTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Raw host device passthrough (devices)'**
  String get composeRiskDevicesTitle;

  /// No description provided for @composeRiskDockerSockTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Docker socket mounted (/var/run/docker.sock)'**
  String get composeRiskDockerSockTitle;

  /// No description provided for @composeRiskHostMountTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Sensitive host system path mounted'**
  String get composeRiskHostMountTitle;

  /// No description provided for @composeRiskHostNetTitle.
  ///
  /// In en, this message translates to:
  /// **'Notice: Uses host network mode (network_mode: host)'**
  String get composeRiskHostNetTitle;

  /// No description provided for @composeRiskLatestTagTitle.
  ///
  /// In en, this message translates to:
  /// **'Notice: Floating image tag (:latest)'**
  String get composeRiskLatestTagTitle;

  /// No description provided for @composeRiskRootUserTitle.
  ///
  /// In en, this message translates to:
  /// **'Notice: Container runs explicitly as root (UID 0)'**
  String get composeRiskRootUserTitle;

  /// No description provided for @composeRiskWeakPwdTitle.
  ///
  /// In en, this message translates to:
  /// **'Notice: Weak default password in environment variables'**
  String get composeRiskWeakPwdTitle;

  /// No description provided for @composeRiskReservedPortTitle.
  ///
  /// In en, this message translates to:
  /// **'Notice: Privileged (<1024) or reserved TrueNAS port'**
  String get composeRiskReservedPortTitle;

  /// No description provided for @composeRiskPrivilegedDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" requests privileged mode, granting near-full host kernel access. Only confirm for trusted tools.'**
  String composeRiskPrivilegedDesc(Object p0);

  /// No description provided for @composeRiskCapsDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" requests dangerous Linux capabilities{p1}, which may allow container escape or bypassing host permissions.'**
  String composeRiskCapsDesc(Object p0, Object p1);

  /// No description provided for @composeRiskHostNsDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" shares host kernel namespaces{p1}, allowing direct visibility or interference with host processes.'**
  String composeRiskHostNsDesc(Object p0, Object p1);

  /// No description provided for @composeRiskSecOptDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" disables kernel confinement{p1}, widening container escape risk.'**
  String composeRiskSecOptDesc(Object p0, Object p1);

  /// No description provided for @composeRiskDevicesDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" passes through raw host hardware/disks{p1}, bypassing ZFS isolation.'**
  String composeRiskDevicesDesc(Object p0, Object p1);

  /// No description provided for @composeRiskDockerSockDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" mounts /var/run/docker.sock, giving full control over all Docker containers on TrueNAS.'**
  String composeRiskDockerSockDesc(Object p0);

  /// No description provided for @composeRiskHostMountDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" mounts sensitive host path{p1}, risking accidental reads or modification of TrueNAS OS files.'**
  String composeRiskHostMountDesc(Object p0, Object p1);

  /// No description provided for @composeRiskHostNetDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" shares the NAS host network stack directly.'**
  String composeRiskHostNetDesc(Object p0);

  /// No description provided for @composeRiskLatestTagDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" uses an unpinned :latest image{p1}; behavior may change unexpectedly on repull.'**
  String composeRiskLatestTagDesc(Object p0, Object p1);

  /// No description provided for @composeRiskRootUserDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" runs explicitly as root{p1}; consider TrueNAS apps (568:568) when mounting shared spaces.'**
  String composeRiskRootUserDesc(Object p0, Object p1);

  /// No description provided for @composeRiskWeakPwdDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" environment variable{p1} uses a weak default password. Change it immediately after deploy.'**
  String composeRiskWeakPwdDesc(Object p0, Object p1);

  /// No description provided for @composeRiskReservedPortDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" maps a privileged (<1024) or reserved TrueNAS port{p1}; a safe high port has been suggested.'**
  String composeRiskReservedPortDesc(Object p0, Object p1);

  /// No description provided for @curatedBestForImmich.
  ///
  /// In en, this message translates to:
  /// **'Best Google Photos replacement backed by TrueNAS Official Catalog for 1-click upgrades & rollbacks'**
  String get curatedBestForImmich;

  /// No description provided for @curatedBestForJellyfin.
  ///
  /// In en, this message translates to:
  /// **'Open-source hardware-accelerated home cinema backed by Official Catalog; pairs great with Infuse & Smart TVs'**
  String get curatedBestForJellyfin;

  /// No description provided for @curatedBestForQbittorrent.
  ///
  /// In en, this message translates to:
  /// **'Clean BT/PT download engine mounted to Shared Spaces, backed by TrueNAS Official Catalog'**
  String get curatedBestForQbittorrent;

  /// No description provided for @curatedBestForTailscale.
  ///
  /// In en, this message translates to:
  /// **'Effortless zero-config mesh VPN with smooth mobile direct peer-to-peer access'**
  String get curatedBestForTailscale;

  /// No description provided for @curatedBestForZerotier.
  ///
  /// In en, this message translates to:
  /// **'Supports self-hosted Moon relays and virtual Layer-2 LAN for complex networks'**
  String get curatedBestForZerotier;

  /// No description provided for @curatedBestForSyncthing.
  ///
  /// In en, this message translates to:
  /// **'Zero-cloud-fee encrypted friend-to-friend off-site disaster recovery with obfuscated filenames'**
  String get curatedBestForSyncthing;

  /// No description provided for @curatedBestForFilebrowser.
  ///
  /// In en, this message translates to:
  /// **'Ultra-lightweight web file manager & quick temporary link sharing out of the box'**
  String get curatedBestForFilebrowser;

  /// No description provided for @curatedBestForOpenlist.
  ///
  /// In en, this message translates to:
  /// **'Multi-cloud-drive aggregator & WebDAV mounter unifying local NAS and cloud storage'**
  String get curatedBestForOpenlist;

  /// No description provided for @mailPresetQqLabel.
  ///
  /// In en, this message translates to:
  /// **'QQ Mail'**
  String get mailPresetQqLabel;

  /// No description provided for @mailPresetQqHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the 16-char SMTP Authorization Code from QQ Mail Settings → Account → POP3/SMTP (not your QQ password).'**
  String get mailPresetQqHint;

  /// No description provided for @mailPreset163Label.
  ///
  /// In en, this message translates to:
  /// **'NetEase 163 Mail'**
  String get mailPreset163Label;

  /// No description provided for @mailPreset163Hint.
  ///
  /// In en, this message translates to:
  /// **'Enter the client Authorization Code generated after enabling SMTP in NetEase 163 Mail.'**
  String get mailPreset163Hint;

  /// No description provided for @mailPresetGmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Gmail (App Password)'**
  String get mailPresetGmailLabel;

  /// No description provided for @mailPresetGmailHint.
  ///
  /// In en, this message translates to:
  /// **'Use a 16-character Google App Password generated in your Google Account Security settings.'**
  String get mailPresetGmailHint;

  /// No description provided for @mailPresetOutlookLabel.
  ///
  /// In en, this message translates to:
  /// **'Outlook / Office 365'**
  String get mailPresetOutlookLabel;

  /// No description provided for @mailPresetOutlookHint.
  ///
  /// In en, this message translates to:
  /// **'Uses port 587 STARTTLS encryption with SMTP authentication.'**
  String get mailPresetOutlookHint;

  /// No description provided for @mailPresetCustomLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom SMTP Server'**
  String get mailPresetCustomLabel;

  /// No description provided for @mailPresetCustomHint.
  ///
  /// In en, this message translates to:
  /// **'Manually enter your SMTP host, port, and encryption mode (SSL/465 or TLS/587 recommended).'**
  String get mailPresetCustomHint;

  /// No description provided for @cronSummaryHourly.
  ///
  /// In en, this message translates to:
  /// **'Hourly (:{p0})'**
  String cronSummaryHourly(Object p0);

  /// No description provided for @cronSummaryDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily {p0}:{p1}'**
  String cronSummaryDaily(Object p0, Object p1);

  /// No description provided for @cronSummaryWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly({p0}) {p1}:{p2}'**
  String cronSummaryWeekly(Object p0, Object p1, Object p2);

  /// No description provided for @cronSummaryMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly day {p0} {p1}:{p2}'**
  String cronSummaryMonthly(Object p0, Object p1, Object p2);

  /// No description provided for @scrutinyAttrReallocated.
  ///
  /// In en, this message translates to:
  /// **'SMART 5 Reallocated Sectors'**
  String get scrutinyAttrReallocated;

  /// No description provided for @scrutinyAttrSpinRetry.
  ///
  /// In en, this message translates to:
  /// **'SMART 10 Spin Retry Count'**
  String get scrutinyAttrSpinRetry;

  /// No description provided for @scrutinyAttrEndToEnd.
  ///
  /// In en, this message translates to:
  /// **'SMART 184 End-to-End Error'**
  String get scrutinyAttrEndToEnd;

  /// No description provided for @scrutinyAttrUncorrectable.
  ///
  /// In en, this message translates to:
  /// **'SMART 187 Reported Uncorrectable'**
  String get scrutinyAttrUncorrectable;

  /// No description provided for @scrutinyAttrCmdTimeout.
  ///
  /// In en, this message translates to:
  /// **'SMART 188 Command Timeout'**
  String get scrutinyAttrCmdTimeout;

  /// No description provided for @scrutinyAttrReallocEvent.
  ///
  /// In en, this message translates to:
  /// **'SMART 196 Reallocated Events'**
  String get scrutinyAttrReallocEvent;

  /// No description provided for @scrutinyAttrPending.
  ///
  /// In en, this message translates to:
  /// **'SMART 197 Current Pending Sectors'**
  String get scrutinyAttrPending;

  /// No description provided for @scrutinyAttrOfflineUnc.
  ///
  /// In en, this message translates to:
  /// **'SMART 198 Offline Uncorrectable'**
  String get scrutinyAttrOfflineUnc;

  /// No description provided for @scrutinyAttrUdmaCrc.
  ///
  /// In en, this message translates to:
  /// **'SMART 199 UDMA CRC Errors'**
  String get scrutinyAttrUdmaCrc;

  /// No description provided for @scrutinyAttrNvmeSpare.
  ///
  /// In en, this message translates to:
  /// **'NVMe Available Spare'**
  String get scrutinyAttrNvmeSpare;

  /// No description provided for @scrutinyAttrNvmeUsed.
  ///
  /// In en, this message translates to:
  /// **'NVMe Percentage Used'**
  String get scrutinyAttrNvmeUsed;

  /// No description provided for @scrutinyAttrNvmeMediaErr.
  ///
  /// In en, this message translates to:
  /// **'NVMe Media Errors'**
  String get scrutinyAttrNvmeMediaErr;

  /// No description provided for @scrutinyAttrNvmeCritWarn.
  ///
  /// In en, this message translates to:
  /// **'NVMe Critical Warning'**
  String get scrutinyAttrNvmeCritWarn;

  /// No description provided for @scrutinyAttrGeneric.
  ///
  /// In en, this message translates to:
  /// **'SMART Attribute {p0}'**
  String scrutinyAttrGeneric(Object p0);

  /// No description provided for @scrutinyPowerOnYears.
  ///
  /// In en, this message translates to:
  /// **'{p0}h (~{p1} yr)'**
  String scrutinyPowerOnYears(Object p0, Object p1);

  /// No description provided for @scrutinyPowerOnDays.
  ///
  /// In en, this message translates to:
  /// **'{p0}h ({p1}d)'**
  String scrutinyPowerOnDays(Object p0, Object p1);

  /// No description provided for @extStoreCasaOsDesc.
  ///
  /// In en, this message translates to:
  /// **'Official CasaOS community app store (~180 home apps, lightweight release ZIP ~1.5 MB).'**
  String get extStoreCasaOsDesc;

  /// No description provided for @extStoreLinuxServerDesc.
  ///
  /// In en, this message translates to:
  /// **'240+ curated LinuxServer.io container apps (continuously maintained, ~2.9 MB).'**
  String get extStoreLinuxServerDesc;

  /// No description provided for @extStoreBigBearDesc.
  ///
  /// In en, this message translates to:
  /// **'Popular bilingual community app store (~150 apps, lightweight release ZIP ~0.2 MB).'**
  String get extStoreBigBearDesc;

  /// No description provided for @extStoreWisdomSkyDesc.
  ///
  /// In en, this message translates to:
  /// **'Curated third-party self-hosted app store maintained by WisdomSky (~60 apps, ~1.3 MB).'**
  String get extStoreWisdomSkyDesc;

  /// No description provided for @carePackTzTitle.
  ///
  /// In en, this message translates to:
  /// **'Timezone, NTP & Force HTTPS'**
  String get carePackTzTitle;

  /// No description provided for @carePackTzDone.
  ///
  /// In en, this message translates to:
  /// **'Timezone ({p0}), NTP & Force HTTPS are active'**
  String carePackTzDone(Object p0);

  /// No description provided for @carePackTzPending.
  ///
  /// In en, this message translates to:
  /// **'Set timezone ({p0}), NTP ({p1}) & enforce WebUI HTTPS redirect'**
  String carePackTzPending(Object p0, Object p1);

  /// No description provided for @carePackScrubTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly Pool Data Integrity Scrub'**
  String get carePackScrubTitle;

  /// No description provided for @carePackScrubDone.
  ///
  /// In en, this message translates to:
  /// **'All storage pools have scheduled integrity scrubs enabled'**
  String get carePackScrubDone;

  /// No description provided for @carePackScrubPending.
  ///
  /// In en, this message translates to:
  /// **'Schedule monthly Scrub (1st at 02:00) for {p0}'**
  String carePackScrubPending(Object p0);

  /// No description provided for @carePackTrimTitle.
  ///
  /// In en, this message translates to:
  /// **'All-SSD Pool Auto-TRIM Optimization'**
  String get carePackTrimTitle;

  /// No description provided for @carePackTrimDone.
  ///
  /// In en, this message translates to:
  /// **'All SSD pools already have Auto-TRIM enabled (or HDD pools detected)'**
  String get carePackTrimDone;

  /// No description provided for @carePackTrimPending.
  ///
  /// In en, this message translates to:
  /// **'Enable Auto-TRIM on all-SSD pool(s): {p0}'**
  String carePackTrimPending(Object p0);

  /// No description provided for @carePackSmartTitle.
  ///
  /// In en, this message translates to:
  /// **'Scheduled Disk Self-Tests (Weekly Short + Monthly Long)'**
  String get carePackSmartTitle;

  /// No description provided for @carePackSmartDone.
  ///
  /// In en, this message translates to:
  /// **'{p0} scheduled S.M.A.R.T. self-test(s) active'**
  String carePackSmartDone(Object p0);

  /// No description provided for @carePackSmartPending.
  ///
  /// In en, this message translates to:
  /// **'Schedule serial-pinned weekly Short & monthly Long SMART tests (offset from Scrub)'**
  String get carePackSmartPending;

  /// No description provided for @ucPlanWipeTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick-Wipe Unused Drive \"{p0}\"'**
  String ucPlanWipeTitle(Object p0);

  /// No description provided for @ucPlanWipeSummary.
  ///
  /// In en, this message translates to:
  /// **'Erases existing partition tables and stale ZFS labels on \"{p0}\" so it can join a new pool.'**
  String ucPlanWipeSummary(Object p0);

  /// No description provided for @ucPlanWipeStep.
  ///
  /// In en, this message translates to:
  /// **'Quick-wipe drive {p0} (QUICK mode)'**
  String ucPlanWipeStep(Object p0);

  /// No description provided for @ucPlanWipeWarn.
  ///
  /// In en, this message translates to:
  /// **'QUICK wipe erases partition tables and filesystem signatures on {p0}. Existing data will be lost!'**
  String ucPlanWipeWarn(Object p0);

  /// No description provided for @ucPlanCreatePoolTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Storage Pool \"{p0}\"'**
  String ucPlanCreatePoolTitle(Object p0);

  /// No description provided for @ucPlanCreatePoolSummary.
  ///
  /// In en, this message translates to:
  /// **'Format {p0} drive(s) as {p1} and bring ZFS pool \"{p2}\" online.'**
  String ucPlanCreatePoolSummary(Object p0, Object p1, Object p2);

  /// No description provided for @ucPlanCreatePoolStep.
  ///
  /// In en, this message translates to:
  /// **'Create {p0} storage pool \"{p1}\" on {p2}'**
  String ucPlanCreatePoolStep(Object p0, Object p1, Object p2);

  /// No description provided for @ucPlanCreatePoolWarnErase.
  ///
  /// In en, this message translates to:
  /// **'Warning: Creating a storage pool will ERASE ALL EXISTING DATA on the selected drives. This cannot be undone!'**
  String get ucPlanCreatePoolWarnErase;

  /// No description provided for @ucPlanCreatePoolWarnStripe.
  ///
  /// In en, this message translates to:
  /// **'CRITICAL RISK: Zero-redundancy STRIPE offers NO fault tolerance — losing any single drive loses the entire pool!'**
  String get ucPlanCreatePoolWarnStripe;

  /// No description provided for @ucPlanCreatePoolWarnMixedSize.
  ///
  /// In en, this message translates to:
  /// **'Mixed drive sizes detected: pool aligns to the smallest drive capacity.'**
  String get ucPlanCreatePoolWarnMixedSize;

  /// No description provided for @ucPlanCreatePoolWarnNwayMirror.
  ///
  /// In en, this message translates to:
  /// **'N-way Mirror notice: usable capacity equals a single drive when mirroring 3+ drives.'**
  String get ucPlanCreatePoolWarnNwayMirror;

  /// No description provided for @ucPlanCreateSpaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Shared Space \"{p0}\"'**
  String ucPlanCreateSpaceTitle(Object p0);

  /// No description provided for @ucPlanCreateSpaceSummarySnaps.
  ///
  /// In en, this message translates to:
  /// **'Creates dataset, sets family permissions, publishes SMB folder, starts SMB, and enables daily snapshots.'**
  String get ucPlanCreateSpaceSummarySnaps;

  /// No description provided for @ucPlanCreateSpaceSummaryBasic.
  ///
  /// In en, this message translates to:
  /// **'Creates dataset, sets family permissions, publishes SMB folder, and starts SMB service.'**
  String get ucPlanCreateSpaceSummaryBasic;

  /// No description provided for @ucPlanCreateSpaceStepDataset.
  ///
  /// In en, this message translates to:
  /// **'Create protected ZFS dataset \"{p0}\"'**
  String ucPlanCreateSpaceStepDataset(Object p0);

  /// No description provided for @ucPlanCreateSpaceStepAcl.
  ///
  /// In en, this message translates to:
  /// **'Apply Family Permission Matrix (NFSv4 ACL)'**
  String get ucPlanCreateSpaceStepAcl;

  /// No description provided for @ucPlanCreateSpaceStepSmb.
  ///
  /// In en, this message translates to:
  /// **'Publish SMB network folder \"{p0}\"'**
  String ucPlanCreateSpaceStepSmb(Object p0);

  /// No description provided for @ucPlanCreateSpaceStepSmbSvc.
  ///
  /// In en, this message translates to:
  /// **'Ensure Windows/Mac file sharing service (SMB) is running'**
  String get ucPlanCreateSpaceStepSmbSvc;

  /// No description provided for @ucPlanCreateSpaceStepSnaps.
  ///
  /// In en, this message translates to:
  /// **'Enable daily Time-Machine snapshots (keep {p0} days)'**
  String ucPlanCreateSpaceStepSnaps(Object p0);

  /// No description provided for @ucPlanUpdatePermTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Permissions for \"{p0}\"'**
  String ucPlanUpdatePermTitle(Object p0);

  /// No description provided for @ucPlanUpdatePermSummary.
  ///
  /// In en, this message translates to:
  /// **'Updates family member Read/Write/Hidden access recursively using native NFSv4 ACL while preserving system & app permissions.'**
  String get ucPlanUpdatePermSummary;

  /// No description provided for @ucPlanUpdatePermSummaryDiff.
  ///
  /// In en, this message translates to:
  /// **'Permission changes: {p0}'**
  String ucPlanUpdatePermSummaryDiff(Object p0);

  /// No description provided for @ucPlanUpdatePermStep.
  ///
  /// In en, this message translates to:
  /// **'Apply updated Family Permission Matrix recursively to {p0}'**
  String ucPlanUpdatePermStep(Object p0);

  /// No description provided for @ucPlanResetPwdTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Password for \"{p0}\"'**
  String ucPlanResetPwdTitle(Object p0);

  /// No description provided for @ucPlanResetPwdSummary.
  ///
  /// In en, this message translates to:
  /// **'Updates the SMB & local password for \"{p0}\".'**
  String ucPlanResetPwdSummary(Object p0);

  /// No description provided for @ucPlanResetPwdStep.
  ///
  /// In en, this message translates to:
  /// **'Update password for user \"{p0}\"'**
  String ucPlanResetPwdStep(Object p0);

  /// No description provided for @ucPlanDeleteMemberTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Family Member \"{p0}\"'**
  String ucPlanDeleteMemberTitle(Object p0);

  /// No description provided for @ucPlanDeleteMemberSummary.
  ///
  /// In en, this message translates to:
  /// **'Permanently removes local SMB account \"{p0}\". Files already stored in Shared Spaces are not deleted.'**
  String ucPlanDeleteMemberSummary(Object p0);

  /// No description provided for @ucPlanDeleteMemberStep.
  ///
  /// In en, this message translates to:
  /// **'Delete local user \"{p0}\" (UID {p1})'**
  String ucPlanDeleteMemberStep(Object p0, Object p1);

  /// No description provided for @ucPlanDeleteMemberWarn.
  ///
  /// In en, this message translates to:
  /// **'Only the login account is deleted; existing files remain intact in Shared Spaces.'**
  String get ucPlanDeleteMemberWarn;

  /// No description provided for @ucPlanDeleteSpaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Shared Space \"{p0}\"'**
  String ucPlanDeleteSpaceTitle(Object p0);

  /// No description provided for @ucPlanDeleteSpaceSummary.
  ///
  /// In en, this message translates to:
  /// **'Removes SMB shares and permanently deletes dataset \"{p0}\" and all files inside it.'**
  String ucPlanDeleteSpaceSummary(Object p0);

  /// No description provided for @ucPlanDeleteSpaceStepSnap.
  ///
  /// In en, this message translates to:
  /// **'Remove automatic snapshot task for \"{p0}\"'**
  String ucPlanDeleteSpaceStepSnap(Object p0);

  /// No description provided for @ucPlanDeleteSpaceStepSmb.
  ///
  /// In en, this message translates to:
  /// **'Remove SMB share \"{p0}\"'**
  String ucPlanDeleteSpaceStepSmb(Object p0);

  /// No description provided for @ucPlanDeleteSpaceStepDs.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete ZFS dataset \"{p0}\"'**
  String ucPlanDeleteSpaceStepDs(Object p0);

  /// No description provided for @ucPlanDeleteSpaceWarn.
  ///
  /// In en, this message translates to:
  /// **'CRITICAL: Permanently erases all data and snapshots inside \"{p0}\" — cannot be undone!'**
  String ucPlanDeleteSpaceWarn(Object p0);

  /// No description provided for @ucPlanInitDockerTitle.
  ///
  /// In en, this message translates to:
  /// **'Initialize Docker Apps Engine on \"{p0}\"'**
  String ucPlanInitDockerTitle(Object p0);

  /// No description provided for @ucPlanInitDockerSummary.
  ///
  /// In en, this message translates to:
  /// **'Configures TrueNAS official Docker Apps storage pool (creates ix-apps system dataset).'**
  String get ucPlanInitDockerSummary;

  /// No description provided for @ucPlanInitDockerStep.
  ///
  /// In en, this message translates to:
  /// **'Configure TrueNAS Docker Apps pool \"{p0}\"'**
  String ucPlanInitDockerStep(Object p0);

  /// No description provided for @ucPlanInstallOfficialTitle.
  ///
  /// In en, this message translates to:
  /// **'Install Official App {p0} (\"{p1}\")'**
  String ucPlanInstallOfficialTitle(Object p0, Object p1);

  /// No description provided for @ucPlanInstallOfficialSummary.
  ///
  /// In en, this message translates to:
  /// **'Installs \"{p0}\" directly from the official TrueNAS Catalog with 1-click upgrades, version rollbacks, and managed migrations.'**
  String ucPlanInstallOfficialSummary(Object p0);

  /// No description provided for @ucPlanInstallOfficialStep.
  ///
  /// In en, this message translates to:
  /// **'Install official TrueNAS app {p0} as \"{p1}\"'**
  String ucPlanInstallOfficialStep(Object p0, Object p1);

  /// No description provided for @ucPlanGrantAppAclStep.
  ///
  /// In en, this message translates to:
  /// **'Grant app service account (UID 568) access to {p0}'**
  String ucPlanGrantAppAclStep(Object p0);

  /// No description provided for @ucPlanRollbackAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Roll Back App \"{p0}\" to {p1}'**
  String ucPlanRollbackAppTitle(Object p0, Object p1);

  /// No description provided for @ucPlanRollbackAppSummary.
  ///
  /// In en, this message translates to:
  /// **'Rolls back official app \"{p0}\" to catalog version {p1}.'**
  String ucPlanRollbackAppSummary(Object p0, Object p1);

  /// No description provided for @ucPlanRollbackAppStep.
  ///
  /// In en, this message translates to:
  /// **'Roll back official app \"{p0}\" to {p1}'**
  String ucPlanRollbackAppStep(Object p0, Object p1);

  /// No description provided for @ucPlanRollbackAppWarn.
  ///
  /// In en, this message translates to:
  /// **'Rolling back app snapshots may revert internal app configuration changes made after that version.'**
  String get ucPlanRollbackAppWarn;

  /// No description provided for @ucPlanConvertCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Convert \"{p0}\" to Custom Compose'**
  String ucPlanConvertCustomTitle(Object p0);

  /// No description provided for @ucPlanConvertCustomSummary.
  ///
  /// In en, this message translates to:
  /// **'Converts official app \"{p0}\" into an editable Custom Docker Compose app.'**
  String ucPlanConvertCustomSummary(Object p0);

  /// No description provided for @ucPlanConvertCustomStep.
  ///
  /// In en, this message translates to:
  /// **'Convert \"{p0}\" to Custom Compose'**
  String ucPlanConvertCustomStep(Object p0);

  /// No description provided for @ucPlanConvertCustomWarn.
  ///
  /// In en, this message translates to:
  /// **'This conversion is one-way and cannot be reversed back into the official catalog.'**
  String get ucPlanConvertCustomWarn;

  /// No description provided for @ucPlanPullImagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Container Images for \"{p0}\"'**
  String ucPlanPullImagesTitle(Object p0);

  /// No description provided for @ucPlanPullImagesSummary.
  ///
  /// In en, this message translates to:
  /// **'Pulls newer Docker images and redeploys \"{p0}\" while keeping your mounted pool data intact.'**
  String ucPlanPullImagesSummary(Object p0);

  /// No description provided for @ucPlanPullImagesStep.
  ///
  /// In en, this message translates to:
  /// **'Pull latest images and redeploy \"{p0}\"'**
  String ucPlanPullImagesStep(Object p0);

  /// No description provided for @ucPlanDeployComposeTitle.
  ///
  /// In en, this message translates to:
  /// **'Deploy Custom Compose \"{p0}\"'**
  String ucPlanDeployComposeTitle(Object p0);

  /// No description provided for @ucPlanDeployComposeSummary.
  ///
  /// In en, this message translates to:
  /// **'Deploys your TrueNAS-adapted Docker Compose stack via the official TrueNAS app.create API.'**
  String get ucPlanDeployComposeSummary;

  /// No description provided for @ucPlanDeployComposeStep.
  ///
  /// In en, this message translates to:
  /// **'Deploy adapted Custom Compose app \"{p0}\"'**
  String ucPlanDeployComposeStep(Object p0);

  /// No description provided for @ucPlanUpdateComposeTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Custom Compose: {p0}'**
  String ucPlanUpdateComposeTitle(Object p0);

  /// No description provided for @ucPlanUpdateComposeSummary.
  ///
  /// In en, this message translates to:
  /// **'Apply edited Compose YAML to \"{p0}\" via official TrueNAS app.update.'**
  String ucPlanUpdateComposeSummary(Object p0);

  /// No description provided for @ucPlanUpdateComposeStep.
  ///
  /// In en, this message translates to:
  /// **'Update Docker Compose configuration and redeploy \"{p0}\"'**
  String ucPlanUpdateComposeStep(Object p0);

  /// No description provided for @ucPlanInstallCuratedTitle.
  ///
  /// In en, this message translates to:
  /// **'Install {p0} (\"{p1}\")'**
  String ucPlanInstallCuratedTitle(Object p0, Object p1);

  /// No description provided for @ucPlanInstallCuratedSummary.
  ///
  /// In en, this message translates to:
  /// **'Deploys PoolDeck audited, version-pinned Custom Compose app via the official TrueNAS API.'**
  String get ucPlanInstallCuratedSummary;

  /// No description provided for @ucPlanInstallCuratedStep.
  ///
  /// In en, this message translates to:
  /// **'Deploy audited Custom Compose app \"{p0}\"'**
  String ucPlanInstallCuratedStep(Object p0);

  /// No description provided for @ucPlanStartAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Start App \"{p0}\"'**
  String ucPlanStartAppTitle(Object p0);

  /// No description provided for @ucPlanStopAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop App \"{p0}\"'**
  String ucPlanStopAppTitle(Object p0);

  /// No description provided for @ucPlanStartAppSummary.
  ///
  /// In en, this message translates to:
  /// **'Starts the Docker containers for \"{p0}\".'**
  String ucPlanStartAppSummary(Object p0);

  /// No description provided for @ucPlanStopAppSummary.
  ///
  /// In en, this message translates to:
  /// **'Stops the Docker containers for \"{p0}\" without deleting data.'**
  String ucPlanStopAppSummary(Object p0);

  /// No description provided for @ucPlanStartAppStep.
  ///
  /// In en, this message translates to:
  /// **'Start TrueNAS app \"{p0}\"'**
  String ucPlanStartAppStep(Object p0);

  /// No description provided for @ucPlanStopAppStep.
  ///
  /// In en, this message translates to:
  /// **'Stop TrueNAS app \"{p0}\"'**
  String ucPlanStopAppStep(Object p0);

  /// No description provided for @ucPlanRestartAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart / Redeploy App \"{p0}\"'**
  String ucPlanRestartAppTitle(Object p0);

  /// No description provided for @ucPlanRestartAppSummary.
  ///
  /// In en, this message translates to:
  /// **'Redeploys / restarts containers for \"{p0}\" without deleting personal data.'**
  String ucPlanRestartAppSummary(Object p0);

  /// No description provided for @ucPlanRestartAppStep.
  ///
  /// In en, this message translates to:
  /// **'Restart TrueNAS app \"{p0}\"'**
  String ucPlanRestartAppStep(Object p0);

  /// No description provided for @ucPlanUpgradeAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Upgrade App \"{p0}\"'**
  String ucPlanUpgradeAppTitle(Object p0);

  /// No description provided for @ucPlanUpgradeAppSummary.
  ///
  /// In en, this message translates to:
  /// **'Upgrades \"{p0}\" via the official TrueNAS app upgrade pipeline.'**
  String ucPlanUpgradeAppSummary(Object p0);

  /// No description provided for @ucPlanUpgradeAppStep.
  ///
  /// In en, this message translates to:
  /// **'Upgrade TrueNAS app \"{p0}\"'**
  String ucPlanUpgradeAppStep(Object p0);

  /// No description provided for @ucPlanRemoveAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove App \"{p0}\"'**
  String ucPlanRemoveAppTitle(Object p0);

  /// No description provided for @ucPlanRemoveAppSummary.
  ///
  /// In en, this message translates to:
  /// **'Removes the Docker app container and stack config for \"{p0}\" while keeping your mounted storage pool files intact.'**
  String ucPlanRemoveAppSummary(Object p0);

  /// No description provided for @ucPlanRemoveAppStep.
  ///
  /// In en, this message translates to:
  /// **'Delete TrueNAS app \"{p0}\"'**
  String ucPlanRemoveAppStep(Object p0);

  /// No description provided for @ucPlanMountedFolderWarn.
  ///
  /// In en, this message translates to:
  /// **'Mounted folder: {p0} (existing ZFS files remain intact)'**
  String ucPlanMountedFolderWarn(Object p0);

  /// No description provided for @ucPlanAccessPortWarn.
  ///
  /// In en, this message translates to:
  /// **'Access port: {p0}'**
  String ucPlanAccessPortWarn(Object p0);

  /// No description provided for @ucPlanOfflineDriveTitle.
  ///
  /// In en, this message translates to:
  /// **'Safely Offline Faulty Drive ({p0})'**
  String ucPlanOfflineDriveTitle(Object p0);

  /// No description provided for @ucPlanOfflineDriveSummary.
  ///
  /// In en, this message translates to:
  /// **'Detaches failing drive \"{p0}\" cleanly from ZFS before physical removal.'**
  String ucPlanOfflineDriveSummary(Object p0);

  /// No description provided for @ucPlanOfflineDriveStep.
  ///
  /// In en, this message translates to:
  /// **'Offline faulty drive {p0} in pool \"{p1}\"'**
  String ucPlanOfflineDriveStep(Object p0, Object p1);

  /// No description provided for @ucPlanReplaceDriveTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace {p0} → {p1} ({p2})'**
  String ucPlanReplaceDriveTitle(Object p0, Object p1, Object p2);

  /// No description provided for @ucPlanReplaceDriveSummary.
  ///
  /// In en, this message translates to:
  /// **'Formats the spare drive \"{p0}\" and starts ZFS data rebuild (Resilver) to restore pool redundancy.'**
  String ucPlanReplaceDriveSummary(Object p0);

  /// No description provided for @ucPlanReplaceDriveStep.
  ///
  /// In en, this message translates to:
  /// **'Replace faulty drive {p0} with {p1} and start ZFS Resilver'**
  String ucPlanReplaceDriveStep(Object p0, Object p1);

  /// No description provided for @ucPlanReplaceDriveWarn.
  ///
  /// In en, this message translates to:
  /// **'Drive \"{p0}\" will be formatted and all existing data on it will be erased before rebuilding.'**
  String ucPlanReplaceDriveWarn(Object p0);

  /// No description provided for @ucPlanDeleteSnapTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Snapshot \"{p0}\"'**
  String ucPlanDeleteSnapTitle(Object p0);

  /// No description provided for @ucPlanDeleteSnapSummary.
  ///
  /// In en, this message translates to:
  /// **'Permanently deletes historical snapshot \"{p0}\". Current live files are unaffected.'**
  String ucPlanDeleteSnapSummary(Object p0);

  /// No description provided for @ucPlanDeleteSnapStep.
  ///
  /// In en, this message translates to:
  /// **'Delete ZFS snapshot \"{p0}\"'**
  String ucPlanDeleteSnapStep(Object p0);

  /// No description provided for @ucPlanDeleteSnapWarn.
  ///
  /// In en, this message translates to:
  /// **'Deleting this snapshot cannot be undone (current live files remain safe).'**
  String get ucPlanDeleteSnapWarn;

  /// No description provided for @ucPlanTakeSnapTitle.
  ///
  /// In en, this message translates to:
  /// **'Take Instant Snapshot ({p0})'**
  String ucPlanTakeSnapTitle(Object p0);

  /// No description provided for @ucPlanTakeSnapSummary.
  ///
  /// In en, this message translates to:
  /// **'Capture a zero-copy point-in-time snapshot of \"{p0}\" instantly.'**
  String ucPlanTakeSnapSummary(Object p0);

  /// No description provided for @ucPlanTakeSnapStep.
  ///
  /// In en, this message translates to:
  /// **'Create ZFS snapshot \"{p0}\"'**
  String ucPlanTakeSnapStep(Object p0);

  /// No description provided for @ucPlanTimeMachinePolicyTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Time Machine Policy ({p0})'**
  String ucPlanTimeMachinePolicyTitle(Object p0);

  /// No description provided for @ucPlanTimeMachineOffSummary.
  ///
  /// In en, this message translates to:
  /// **'Turn off automatic snapshots for \"{p0}\" (existing snapshots are preserved).'**
  String ucPlanTimeMachineOffSummary(Object p0);

  /// No description provided for @ucPlanTimeMachineOnSummary.
  ///
  /// In en, this message translates to:
  /// **'Configure TrueNAS automatic ZFS snapshots for \"{p0}\" so accidentally deleted files can be recovered anytime.'**
  String ucPlanTimeMachineOnSummary(Object p0);

  /// No description provided for @ucPlanTimeMachineOffStep.
  ///
  /// In en, this message translates to:
  /// **'Remove automatic snapshot schedule for \"{p0}\"'**
  String ucPlanTimeMachineOffStep(Object p0);

  /// No description provided for @ucPlanTimeMachineOnStep.
  ///
  /// In en, this message translates to:
  /// **'Configure automatic ZFS snapshot schedule for \"{p0}\"'**
  String ucPlanTimeMachineOnStep(Object p0);

  /// No description provided for @ucPlanSafeCloneTitle.
  ///
  /// In en, this message translates to:
  /// **'Safe Clone Recovery ({p0})'**
  String ucPlanSafeCloneTitle(Object p0);

  /// No description provided for @ucPlanSafeCloneSummary.
  ///
  /// In en, this message translates to:
  /// **'Recommended & non-destructive: mounts snapshot \"{p0}\" as a temporary recovery folder without overwriting live files.'**
  String ucPlanSafeCloneSummary(Object p0);

  /// No description provided for @ucPlanSafeCloneStep.
  ///
  /// In en, this message translates to:
  /// **'Clone snapshot \"{p0}\" to \"{p1}\"'**
  String ucPlanSafeCloneStep(Object p0, Object p1);

  /// No description provided for @ucPlanRollbackSnapTitle.
  ///
  /// In en, this message translates to:
  /// **'In-Place Rollback to \"{p0}\"'**
  String ucPlanRollbackSnapTitle(Object p0);

  /// No description provided for @ucPlanRollbackSnapSummary.
  ///
  /// In en, this message translates to:
  /// **'Rewinds the entire space back to \"{p0}\"; all newer changes after this snapshot will be permanently lost!'**
  String ucPlanRollbackSnapSummary(Object p0);

  /// No description provided for @ucPlanRollbackSnapStep.
  ///
  /// In en, this message translates to:
  /// **'Rollback dataset \"{p0}\" to {p1}'**
  String ucPlanRollbackSnapStep(Object p0, Object p1);

  /// No description provided for @ucPlanRollbackSnapWarn.
  ///
  /// In en, this message translates to:
  /// **'CRITICAL: In-place rollback PERMANENTLY DESTROYS all changes made AFTER this snapshot! Prefer Safe Clone Recovery.'**
  String get ucPlanRollbackSnapWarn;

  /// No description provided for @ucPlanRollbackSnapNewerWarn.
  ///
  /// In en, this message translates to:
  /// **'Any newer snapshots taken after this point may prevent rollback unless removed first.'**
  String get ucPlanRollbackSnapNewerWarn;

  /// No description provided for @ucPlanSyncthingPairTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair Encrypted Off-site Backup → {p0}'**
  String ucPlanSyncthingPairTitle(Object p0);

  /// No description provided for @ucPlanSyncthingHostTitle.
  ///
  /// In en, this message translates to:
  /// **'Host Encrypted Vault for {p0}'**
  String ucPlanSyncthingHostTitle(Object p0);

  /// No description provided for @ucPlanSyncthingPairSummary.
  ///
  /// In en, this message translates to:
  /// **'Pairs with friend \"{p0}\" using end-to-end content and filename encryption so the remote NAS never sees plaintext.'**
  String ucPlanSyncthingPairSummary(Object p0);

  /// No description provided for @ucPlanSyncthingHostSummary.
  ///
  /// In en, this message translates to:
  /// **'Hosts an encrypted receive-only blind vault for friend \"{p0}\".'**
  String ucPlanSyncthingHostSummary(Object p0);

  /// No description provided for @ucPlanSyncthingAddDeviceStep.
  ///
  /// In en, this message translates to:
  /// **'Add Syncthing peer device \"{p0}\"'**
  String ucPlanSyncthingAddDeviceStep(Object p0);

  /// No description provided for @ucPlanSyncthingShareFolderStep.
  ///
  /// In en, this message translates to:
  /// **'Configure encrypted Syncthing folder \"{p0}\"'**
  String ucPlanSyncthingShareFolderStep(Object p0);

  /// No description provided for @ucPlanCarePackTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply Recommended Care Pack'**
  String get ucPlanCarePackTitle;

  /// No description provided for @ucPlanCarePackSummary.
  ///
  /// In en, this message translates to:
  /// **'Applies {p0} set-and-forget maintenance safeguard(s) via official TrueNAS APIs.'**
  String ucPlanCarePackSummary(Object p0);

  /// No description provided for @ucPlanCarePackStepTz.
  ///
  /// In en, this message translates to:
  /// **'Apply system timezone ({p0}) & enforce HTTPS redirect'**
  String ucPlanCarePackStepTz(Object p0);

  /// No description provided for @ucPlanCarePackStepNtp.
  ///
  /// In en, this message translates to:
  /// **'Add recommended NTP time server: {p0}'**
  String ucPlanCarePackStepNtp(Object p0);

  /// No description provided for @ucPlanCarePackStepScrub.
  ///
  /// In en, this message translates to:
  /// **'Enable monthly data integrity Scrub (1st 02:00) for pool \"{p0}\"'**
  String ucPlanCarePackStepScrub(Object p0);

  /// No description provided for @ucPlanCarePackStepTrim.
  ///
  /// In en, this message translates to:
  /// **'Enable Auto-TRIM for all-SSD pool \"{p0}\"'**
  String ucPlanCarePackStepTrim(Object p0);

  /// No description provided for @ucPlanCarePackStepSmartShort.
  ///
  /// In en, this message translates to:
  /// **'Schedule weekly Sunday 02:00 Quick Disk Self-Test (SMART Short)'**
  String get ucPlanCarePackStepSmartShort;

  /// No description provided for @ucPlanCarePackStepSmartLong.
  ///
  /// In en, this message translates to:
  /// **'Schedule monthly 15th 03:00 Deep Disk Self-Test (SMART Long)'**
  String get ucPlanCarePackStepSmartLong;

  /// No description provided for @ucPlanUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply Official TrueNAS Update ({p0})'**
  String ucPlanUpdateTitle(Object p0);

  /// No description provided for @ucPlanUpdateSummary.
  ///
  /// In en, this message translates to:
  /// **'Download and stage the official update directly via TrueNAS middleware without modifying any system partitions.'**
  String get ucPlanUpdateSummary;

  /// No description provided for @ucPlanUpdateStep.
  ///
  /// In en, this message translates to:
  /// **'Download & stage official TrueNAS update package'**
  String get ucPlanUpdateStep;

  /// No description provided for @ucPlanUpdateWarn.
  ///
  /// In en, this message translates to:
  /// **'Active SMB transfers may briefly pause if you later choose to reboot into the new boot environment.'**
  String get ucPlanUpdateWarn;

  /// No description provided for @ucPlanBulkUpgradeTitle.
  ///
  /// In en, this message translates to:
  /// **'Bulk Upgrade {p0} TrueNAS Apps'**
  String ucPlanBulkUpgradeTitle(Object p0);

  /// No description provided for @ucPlanBulkUpgradeSummary.
  ///
  /// In en, this message translates to:
  /// **'Sequentially upgrades {p0} via official TrueNAS 27.0+ app.upgrade_bulk job.'**
  String ucPlanBulkUpgradeSummary(Object p0);

  /// No description provided for @ucPlanBulkUpgradeStep.
  ///
  /// In en, this message translates to:
  /// **'Upgrade {p0} application(s): {p1}'**
  String ucPlanBulkUpgradeStep(Object p0, Object p1);

  /// No description provided for @ucPlanPoolScrubTitle.
  ///
  /// In en, this message translates to:
  /// **'Start Storage Pool Scrub ({p0})'**
  String ucPlanPoolScrubTitle(Object p0);

  /// No description provided for @ucPlanPoolScrubSummary.
  ///
  /// In en, this message translates to:
  /// **'Starts an online ZFS Scrub check on pool \"{p0}\" to verify every data block checksum and heal silent bit-rot.'**
  String ucPlanPoolScrubSummary(Object p0);

  /// No description provided for @ucPlanPoolScrubStep.
  ///
  /// In en, this message translates to:
  /// **'Start online ZFS Scrub on pool \"{p0}\"'**
  String ucPlanPoolScrubStep(Object p0);

  /// No description provided for @ucPlanPoolScrubWarn.
  ///
  /// In en, this message translates to:
  /// **'Scrub runs safely in the background without taking shares offline, though disk activity may increase temporarily.'**
  String get ucPlanPoolScrubWarn;

  /// No description provided for @ucPlanRebootTitle.
  ///
  /// In en, this message translates to:
  /// **'Reboot TrueNAS Server ({p0})'**
  String ucPlanRebootTitle(Object p0);

  /// No description provided for @ucPlanRebootSummary.
  ///
  /// In en, this message translates to:
  /// **'Gracefully stops shares and Docker apps, flushes ZFS caches, and restarts \"{p0}\".'**
  String ucPlanRebootSummary(Object p0);

  /// No description provided for @ucPlanRebootStep.
  ///
  /// In en, this message translates to:
  /// **'Safely flush ZFS and reboot TrueNAS'**
  String get ucPlanRebootStep;

  /// No description provided for @ucPlanRebootWarn.
  ///
  /// In en, this message translates to:
  /// **'All SMB file shares, apps, and active connections will drop for 1–3 minutes while TrueNAS restarts.'**
  String get ucPlanRebootWarn;

  /// No description provided for @ucPlanShutdownTitle.
  ///
  /// In en, this message translates to:
  /// **'Shut Down TrueNAS Server ({p0})'**
  String ucPlanShutdownTitle(Object p0);

  /// No description provided for @ucPlanShutdownSummary.
  ///
  /// In en, this message translates to:
  /// **'Gracefully stops all services and powers off \"{p0}\". Physical access or Wake-on-LAN / IPMI will be required to turn it back on.'**
  String ucPlanShutdownSummary(Object p0);

  /// No description provided for @ucPlanShutdownStep.
  ///
  /// In en, this message translates to:
  /// **'Safely flush ZFS and power off TrueNAS'**
  String get ucPlanShutdownStep;

  /// No description provided for @ucPlanShutdownWarn.
  ///
  /// In en, this message translates to:
  /// **'Once powered off, PoolDeck cannot wake the NAS remotely unless you have IPMI / Wake-on-LAN.'**
  String get ucPlanShutdownWarn;

  /// No description provided for @wireAppStateRunning.
  ///
  /// In en, this message translates to:
  /// **'RUNNING'**
  String get wireAppStateRunning;

  /// No description provided for @wireAppStateStopped.
  ///
  /// In en, this message translates to:
  /// **'STOPPED'**
  String get wireAppStateStopped;

  /// No description provided for @wireAppStateDeploying.
  ///
  /// In en, this message translates to:
  /// **'DEPLOYING'**
  String get wireAppStateDeploying;

  /// No description provided for @wireAppStateCrashed.
  ///
  /// In en, this message translates to:
  /// **'CRASHED'**
  String get wireAppStateCrashed;

  /// No description provided for @wireDiskStatusOnline.
  ///
  /// In en, this message translates to:
  /// **'ONLINE'**
  String get wireDiskStatusOnline;

  /// No description provided for @wireDiskStatusDegraded.
  ///
  /// In en, this message translates to:
  /// **'DEGRADED'**
  String get wireDiskStatusDegraded;

  /// No description provided for @wireDiskStatusFaulted.
  ///
  /// In en, this message translates to:
  /// **'FAULTED'**
  String get wireDiskStatusFaulted;

  /// No description provided for @wireDiskStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'OFFLINE'**
  String get wireDiskStatusOffline;

  /// No description provided for @wireDiskStatusRemoved.
  ///
  /// In en, this message translates to:
  /// **'REMOVED'**
  String get wireDiskStatusRemoved;

  /// No description provided for @wireDiskStatusUnavail.
  ///
  /// In en, this message translates to:
  /// **'UNAVAIL'**
  String get wireDiskStatusUnavail;

  /// No description provided for @wireUpsModeMaster.
  ///
  /// In en, this message translates to:
  /// **'MASTER'**
  String get wireUpsModeMaster;

  /// No description provided for @wireUpsModeSlave.
  ///
  /// In en, this message translates to:
  /// **'SLAVE'**
  String get wireUpsModeSlave;

  /// No description provided for @wireUpsModeOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get wireUpsModeOk;

  /// No description provided for @wireJobStateWaiting.
  ///
  /// In en, this message translates to:
  /// **'WAITING'**
  String get wireJobStateWaiting;

  /// No description provided for @wireJobStateRunning.
  ///
  /// In en, this message translates to:
  /// **'RUNNING'**
  String get wireJobStateRunning;

  /// No description provided for @wireJobStateSuccess.
  ///
  /// In en, this message translates to:
  /// **'SUCCESS'**
  String get wireJobStateSuccess;

  /// No description provided for @wireJobStateFailed.
  ///
  /// In en, this message translates to:
  /// **'FAILED'**
  String get wireJobStateFailed;

  /// No description provided for @wireJobStateAborted.
  ///
  /// In en, this message translates to:
  /// **'ABORTED'**
  String get wireJobStateAborted;

  /// No description provided for @wireJobDescSpaceReady.
  ///
  /// In en, this message translates to:
  /// **'Shared space \"{p0}\" is ready to use!'**
  String wireJobDescSpaceReady(Object p0);

  /// No description provided for @wireJobDescGrantingAcl.
  ///
  /// In en, this message translates to:
  /// **'Granting app service account (UID {p0}) access to {p1}...'**
  String wireJobDescGrantingAcl(Object p0, Object p1);

  /// No description provided for @wireJobDescCreatingDataset.
  ///
  /// In en, this message translates to:
  /// **'Creating dataset {p0}'**
  String wireJobDescCreatingDataset(Object p0);

  /// No description provided for @wireJobDescApplyingPerms.
  ///
  /// In en, this message translates to:
  /// **'Applying family permissions...'**
  String get wireJobDescApplyingPerms;

  /// No description provided for @wireJobDescPublishingSmb.
  ///
  /// In en, this message translates to:
  /// **'Publishing SMB share {p0}'**
  String wireJobDescPublishingSmb(Object p0);

  /// No description provided for @wireJobDescEnablingSmb.
  ///
  /// In en, this message translates to:
  /// **'Enabling SMB file sharing service...'**
  String get wireJobDescEnablingSmb;

  /// No description provided for @wireJobDescConfigApplied.
  ///
  /// In en, this message translates to:
  /// **'Requested configuration applied'**
  String get wireJobDescConfigApplied;

  /// No description provided for @wireJobDescConfiguringSnaps.
  ///
  /// In en, this message translates to:
  /// **'Configuring daily Time-Machine snapshots...'**
  String get wireJobDescConfiguringSnaps;

  /// No description provided for @wireValPoolExists.
  ///
  /// In en, this message translates to:
  /// **'A storage pool named \"{p0}\" already exists.'**
  String wireValPoolExists(Object p0);

  /// No description provided for @wireValMinDrives.
  ///
  /// In en, this message translates to:
  /// **'{p0} requires at least {p1} drive(s).'**
  String wireValMinDrives(Object p0, Object p1);

  /// No description provided for @wireValSelectAtLeast.
  ///
  /// In en, this message translates to:
  /// **'Select enough unused drives to create this storage pool.'**
  String get wireValSelectAtLeast;

  /// No description provided for @wireValBlockedProtectedAcl.
  ///
  /// In en, this message translates to:
  /// **'Blocked automatic ACL mutation on Read-Only Protected dataset. Choose a writable space or mount read-only.'**
  String get wireValBlockedProtectedAcl;

  /// No description provided for @wireValContainerPathAbsolute.
  ///
  /// In en, this message translates to:
  /// **'Container mount path must be an absolute path starting with \"/\" (e.g. /media) without \"..\".'**
  String get wireValContainerPathAbsolute;

  /// No description provided for @wireValDuplicateContainerMount.
  ///
  /// In en, this message translates to:
  /// **'Duplicate container mount path \"{p0}\".'**
  String wireValDuplicateContainerMount(Object p0);

  /// No description provided for @wireClientHintTailscale.
  ///
  /// In en, this message translates to:
  /// **'Install the official Tailscale app on your phone/computer and sign in to connect securely from anywhere.'**
  String get wireClientHintTailscale;

  /// No description provided for @wireClientHintZerotier.
  ///
  /// In en, this message translates to:
  /// **'Authorize this NAS node in my.zerotier.com, then enter its ZeroTier IP as your PoolDeck remote address.'**
  String get wireClientHintZerotier;

  /// No description provided for @wireClientHintImmich.
  ///
  /// In en, this message translates to:
  /// **'Install the official Immich mobile app and point it to http://<NAS-IP>:2283 for automatic photo backup.'**
  String get wireClientHintImmich;

  /// No description provided for @wireClientHintJellyfin.
  ///
  /// In en, this message translates to:
  /// **'Use Infuse, Swiftfin, Findroid, or the official Jellyfin client pointing to http://<NAS-IP>:8096.'**
  String get wireClientHintJellyfin;

  /// No description provided for @wireClientHintSyncthing.
  ///
  /// In en, this message translates to:
  /// **'Pair directly inside PoolDeck Off-Site Peer Backup or manage at http://<NAS-IP>:8384.'**
  String get wireClientHintSyncthing;

  /// No description provided for @wireClientHintFilebrowser.
  ///
  /// In en, this message translates to:
  /// **'Open http://<NAS-IP>:8085 in your browser and sign in with the generated admin password (save it securely).'**
  String get wireClientHintFilebrowser;

  /// No description provided for @wireClientHintQbittorrent.
  ///
  /// In en, this message translates to:
  /// **'Open http://<NAS-IP>:30024 (or your chosen port); find the temporary password in Live Logs on first launch.'**
  String get wireClientHintQbittorrent;

  /// No description provided for @wireClientHintOpenlist.
  ///
  /// In en, this message translates to:
  /// **'Open http://<NAS-IP>:5244 in your browser; view the initial admin password in Live Logs on first launch.'**
  String get wireClientHintOpenlist;

  /// No description provided for @wireScrubMonthly.
  ///
  /// In en, this message translates to:
  /// **'Day {p0} at {p1}'**
  String wireScrubMonthly(Object p0, Object p1);

  /// No description provided for @wireScrubDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily at {p0}'**
  String wireScrubDaily(Object p0);

  /// No description provided for @wireScrubWeekly.
  ///
  /// In en, this message translates to:
  /// **'Every {p0} at {p1}'**
  String wireScrubWeekly(Object p0, Object p1);

  /// No description provided for @weekdaySun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get weekdaySun;

  /// No description provided for @weekdayMon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get weekdayMon;

  /// No description provided for @weekdayTue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get weekdayTue;

  /// No description provided for @weekdayWed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get weekdayWed;

  /// No description provided for @weekdayThu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get weekdayThu;

  /// No description provided for @weekdayFri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get weekdayFri;

  /// No description provided for @weekdaySat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get weekdaySat;

  /// No description provided for @vdevFriendlyMirror.
  ///
  /// In en, this message translates to:
  /// **'MIRROR'**
  String get vdevFriendlyMirror;

  /// No description provided for @vdevFriendlyRaidz1.
  ///
  /// In en, this message translates to:
  /// **'RAIDZ1'**
  String get vdevFriendlyRaidz1;

  /// No description provided for @vdevFriendlyRaidz2.
  ///
  /// In en, this message translates to:
  /// **'RAIDZ2'**
  String get vdevFriendlyRaidz2;

  /// No description provided for @vdevFriendlyStripe.
  ///
  /// In en, this message translates to:
  /// **'STRIPE'**
  String get vdevFriendlyStripe;

  /// No description provided for @familyCardDefaultUserHint.
  ///
  /// In en, this message translates to:
  /// **'your family account'**
  String get familyCardDefaultUserHint;

  /// No description provided for @familyCardHeaderShare.
  ///
  /// In en, this message translates to:
  /// **'📁 Shared Folder: {p0}'**
  String familyCardHeaderShare(Object p0);

  /// No description provided for @familyCardHeaderAccount.
  ///
  /// In en, this message translates to:
  /// **'👤 Account: {p0}'**
  String familyCardHeaderAccount(Object p0);

  /// No description provided for @familyCardSectionLan.
  ///
  /// In en, this message translates to:
  /// **'🏠 On Home Wi-Fi:'**
  String get familyCardSectionLan;

  /// No description provided for @familyCardLineWinLan.
  ///
  /// In en, this message translates to:
  /// **'• Windows File Explorer address bar: {p0}'**
  String familyCardLineWinLan(Object p0);

  /// No description provided for @familyCardLineMacLan.
  ///
  /// In en, this message translates to:
  /// **'• macOS Finder (⌘+K Connect to Server): {p0}'**
  String familyCardLineMacLan(Object p0);

  /// No description provided for @familyCardLineIosLan.
  ///
  /// In en, this message translates to:
  /// **'• iPhone / iPad Files app → Connect to Server → {p0}'**
  String familyCardLineIosLan(Object p0);

  /// No description provided for @familyCardLineAndroidLan.
  ///
  /// In en, this message translates to:
  /// **'• Android (Files / CX File Explorer / Solid Explorer): LAN SMB → Host {p0}, Share {p1}'**
  String familyCardLineAndroidLan(Object p0, Object p1);

  /// No description provided for @familyCardSectionRemote.
  ///
  /// In en, this message translates to:
  /// **'🌍 Over Encrypted Mesh VPN:'**
  String get familyCardSectionRemote;

  /// No description provided for @familyCardLineWinRemote.
  ///
  /// In en, this message translates to:
  /// **'• Windows: {p0}'**
  String familyCardLineWinRemote(Object p0);

  /// No description provided for @familyCardLineMacRemote.
  ///
  /// In en, this message translates to:
  /// **'• macOS / iOS: {p0}'**
  String familyCardLineMacRemote(Object p0);

  /// No description provided for @familyCardLineAndroidRemote.
  ///
  /// In en, this message translates to:
  /// **'• Android SMB Host: {p0} / {p1}'**
  String familyCardLineAndroidRemote(Object p0, Object p1);

  /// No description provided for @appOsKeychainIsUnavailableUnlock.
  ///
  /// In en, this message translates to:
  /// **'OS Keychain is unavailable. Unlock your system keychain and retry.'**
  String get appOsKeychainIsUnavailableUnlock;

  /// No description provided for @appAuthenticateToUnlockPooldeck.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to unlock PoolDeck'**
  String get appAuthenticateToUnlockPooldeck;

  /// No description provided for @appAuthenticationFailedPleaseTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Please try again.'**
  String get appAuthenticationFailedPleaseTryAgain;

  /// No description provided for @appPooldeckIsLocked.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck is Locked'**
  String get appPooldeckIsLocked;

  /// No description provided for @appOsKeychainIsUnavailablePooldeck.
  ///
  /// In en, this message translates to:
  /// **'OS Keychain is unavailable. PoolDeck stays locked to protect stored credentials. Unlock your keychain and retry.'**
  String get appOsKeychainIsUnavailablePooldeck;

  /// No description provided for @appBiometricLockIsEnabledAuthenticate.
  ///
  /// In en, this message translates to:
  /// **'Biometric lock is enabled. Authenticate to access saved TrueNAS credentials and controls.'**
  String get appBiometricLockIsEnabledAuthenticate;

  /// No description provided for @appRetryKeychain.
  ///
  /// In en, this message translates to:
  /// **'Retry Keychain'**
  String get appRetryKeychain;

  /// No description provided for @appUnlockWithBiometrics.
  ///
  /// In en, this message translates to:
  /// **'Unlock with Biometrics'**
  String get appUnlockWithBiometrics;

  /// No description provided for @acctShowBuiltInAccounts.
  ///
  /// In en, this message translates to:
  /// **'Show Built-in Accounts'**
  String get acctShowBuiltInAccounts;

  /// No description provided for @acctManageFamilyMemberAccountsFor.
  ///
  /// In en, this message translates to:
  /// **'Manage family member accounts for shared folders'**
  String get acctManageFamilyMemberAccountsFor;

  /// No description provided for @acctRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get acctRefresh;

  /// No description provided for @acctAddFamilyMember.
  ///
  /// In en, this message translates to:
  /// **'Add Family Member'**
  String get acctAddFamilyMember;

  /// No description provided for @acctAddGroup.
  ///
  /// In en, this message translates to:
  /// **'Add Group'**
  String get acctAddGroup;

  /// No description provided for @acctLocalUsers.
  ///
  /// In en, this message translates to:
  /// **'Local Users'**
  String get acctLocalUsers;

  /// No description provided for @acctFamilyMemberAccounts.
  ///
  /// In en, this message translates to:
  /// **'Family Member Accounts'**
  String get acctFamilyMemberAccounts;

  /// No description provided for @acctAccountsEditEmailSshPublic.
  ///
  /// In en, this message translates to:
  /// **'{p0} accounts (edit email, SSH public key, shell & groups)'**
  String acctAccountsEditEmailSshPublic(String p0);

  /// No description provided for @acctMemberSEditPasswordEmail.
  ///
  /// In en, this message translates to:
  /// **'{p0} member(s) (edit password, email, or lock access)'**
  String acctMemberSEditPasswordEmail(String p0);

  /// No description provided for @acctLocalGroups.
  ///
  /// In en, this message translates to:
  /// **'Local Groups'**
  String get acctLocalGroups;

  /// No description provided for @acctGroupsSupportsCustomGidFor.
  ///
  /// In en, this message translates to:
  /// **'{p0} groups (supports custom GID for Docker PGID)'**
  String acctGroupsSupportsCustomGidFor(String p0);

  /// No description provided for @acctNoCustomGroupsYet.
  ///
  /// In en, this message translates to:
  /// **'No custom groups yet.'**
  String get acctNoCustomGroupsYet;

  /// No description provided for @acctUpdatedPasswordFor.
  ///
  /// In en, this message translates to:
  /// **'Updated password for \"{p0}\"'**
  String acctUpdatedPasswordFor(String p0);

  /// No description provided for @acctDeletedAccount.
  ///
  /// In en, this message translates to:
  /// **'Deleted account \"{p0}\"'**
  String acctDeletedAccount(String p0);

  /// No description provided for @acctAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get acctAdmin;

  /// No description provided for @acctMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get acctMember;

  /// No description provided for @acctLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get acctLocal;

  /// No description provided for @acctSshKeyOk.
  ///
  /// In en, this message translates to:
  /// **'SSH Key OK'**
  String get acctSshKeyOk;

  /// No description provided for @acctLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get acctLocked;

  /// No description provided for @acctSharedFoldersEnabled.
  ///
  /// In en, this message translates to:
  /// **'Shared folders enabled'**
  String get acctSharedFoldersEnabled;

  /// No description provided for @acctSharingOff.
  ///
  /// In en, this message translates to:
  /// **'Sharing off'**
  String get acctSharingOff;

  /// No description provided for @acctEditProfileSshKey.
  ///
  /// In en, this message translates to:
  /// **'Edit Profile & SSH Key'**
  String get acctEditProfileSshKey;

  /// No description provided for @acctEditMember.
  ///
  /// In en, this message translates to:
  /// **'Edit Member'**
  String get acctEditMember;

  /// No description provided for @acctResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get acctResetPassword;

  /// No description provided for @acctDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get acctDelete;

  /// No description provided for @acctEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get acctEdit;

  /// No description provided for @acctGroupDeleted.
  ///
  /// In en, this message translates to:
  /// **'Group deleted'**
  String get acctGroupDeleted;

  /// No description provided for @acctUserUpdated.
  ///
  /// In en, this message translates to:
  /// **'User \"{p0}\" updated'**
  String acctUserUpdated(String p0);

  /// No description provided for @acctEditUser.
  ///
  /// In en, this message translates to:
  /// **'Edit User \"{p0}\"'**
  String acctEditUser(String p0);

  /// No description provided for @acctFullName.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get acctFullName;

  /// No description provided for @acctEmailForSystemAlerts.
  ///
  /// In en, this message translates to:
  /// **'Email (for system alerts)'**
  String get acctEmailForSystemAlerts;

  /// No description provided for @acctSshPublicKey.
  ///
  /// In en, this message translates to:
  /// **'SSH Public Key'**
  String get acctSshPublicKey;

  /// No description provided for @acctAllowsPasswordlessSshLoginAnd.
  ///
  /// In en, this message translates to:
  /// **'Allows passwordless SSH login and satisfies the SSH Anti-Lockout Guard.'**
  String get acctAllowsPasswordlessSshLoginAnd;

  /// No description provided for @acctLoginShell.
  ///
  /// In en, this message translates to:
  /// **'Login Shell'**
  String get acctLoginShell;

  /// No description provided for @acctResetPasswordLeaveBlankTo.
  ///
  /// In en, this message translates to:
  /// **'Reset Password (leave blank to keep)'**
  String get acctResetPasswordLeaveBlankTo;

  /// No description provided for @acctSmbAuthentication.
  ///
  /// In en, this message translates to:
  /// **'SMB Authentication'**
  String get acctSmbAuthentication;

  /// No description provided for @acctAllowSharedFolderAccess.
  ///
  /// In en, this message translates to:
  /// **'Allow Shared Folder Access'**
  String get acctAllowSharedFolderAccess;

  /// No description provided for @acctLockAccount.
  ///
  /// In en, this message translates to:
  /// **'Lock Account'**
  String get acctLockAccount;

  /// No description provided for @acctPauseMemberAccess.
  ///
  /// In en, this message translates to:
  /// **'Pause Member Access'**
  String get acctPauseMemberAccess;

  /// No description provided for @acctAuxiliaryGroups.
  ///
  /// In en, this message translates to:
  /// **'Auxiliary Groups'**
  String get acctAuxiliaryGroups;

  /// No description provided for @acctReviewSave.
  ///
  /// In en, this message translates to:
  /// **'Review & Save'**
  String get acctReviewSave;

  /// No description provided for @acctGroupSaved.
  ///
  /// In en, this message translates to:
  /// **'Group saved'**
  String get acctGroupSaved;

  /// No description provided for @acctEditGroup.
  ///
  /// In en, this message translates to:
  /// **'Edit Group \"{p0}\"'**
  String acctEditGroup(String p0);

  /// No description provided for @acctNewLocalGroup.
  ///
  /// In en, this message translates to:
  /// **'New Local Group'**
  String get acctNewLocalGroup;

  /// No description provided for @acctGroupName.
  ///
  /// In en, this message translates to:
  /// **'Group Name'**
  String get acctGroupName;

  /// No description provided for @acctEGMediaDocker.
  ///
  /// In en, this message translates to:
  /// **'e.g. media / docker'**
  String get acctEGMediaDocker;

  /// No description provided for @acctCustomGidOptional.
  ///
  /// In en, this message translates to:
  /// **'Custom GID (optional)'**
  String get acctCustomGidOptional;

  /// No description provided for @acctSambaAuthenticationSmbGroup.
  ///
  /// In en, this message translates to:
  /// **'Samba Authentication (SMB Group)'**
  String get acctSambaAuthenticationSmbGroup;

  /// No description provided for @acctGroupMembers.
  ///
  /// In en, this message translates to:
  /// **'Group Members'**
  String get acctGroupMembers;

  /// No description provided for @acctNewPasswordMin4Chars.
  ///
  /// In en, this message translates to:
  /// **'New Password (min 4 chars)'**
  String get acctNewPasswordMin4Chars;

  /// No description provided for @acctConfirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get acctConfirmNewPassword;

  /// No description provided for @acctMinimum4Characters.
  ///
  /// In en, this message translates to:
  /// **'Minimum 4 characters'**
  String get acctMinimum4Characters;

  /// No description provided for @acctPasswordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get acctPasswordsDoNotMatch;

  /// No description provided for @acctPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get acctPreview;

  /// No description provided for @uiStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get uiStorage;

  /// No description provided for @uiShares.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get uiShares;

  /// No description provided for @uiApps.
  ///
  /// In en, this message translates to:
  /// **'Apps'**
  String get uiApps;

  /// No description provided for @uiVirtualization.
  ///
  /// In en, this message translates to:
  /// **'Virtualization'**
  String get uiVirtualization;

  /// No description provided for @uiSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get uiSystem;

  /// No description provided for @uiPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get uiPreferences;

  /// No description provided for @appHubSyncOfficialTruenasCatalog.
  ///
  /// In en, this message translates to:
  /// **'Sync Official TrueNAS Catalog'**
  String get appHubSyncOfficialTruenasCatalog;

  /// No description provided for @appHubApps.
  ///
  /// In en, this message translates to:
  /// **'Apps'**
  String get appHubApps;

  /// No description provided for @appHubCurated.
  ///
  /// In en, this message translates to:
  /// **'Curated'**
  String get appHubCurated;

  /// No description provided for @appHubMarket.
  ///
  /// In en, this message translates to:
  /// **'Market'**
  String get appHubMarket;

  /// No description provided for @appHubVms.
  ///
  /// In en, this message translates to:
  /// **'VMs'**
  String get appHubVms;

  /// No description provided for @appHubImportCompose.
  ///
  /// In en, this message translates to:
  /// **'Import Compose'**
  String get appHubImportCompose;

  /// No description provided for @appHubStores.
  ///
  /// In en, this message translates to:
  /// **'Stores'**
  String get appHubStores;

  /// No description provided for @appHubMyApps.
  ///
  /// In en, this message translates to:
  /// **'My Apps ({p0})'**
  String appHubMyApps(String p0);

  /// No description provided for @appHubMarketplace.
  ///
  /// In en, this message translates to:
  /// **'Marketplace'**
  String get appHubMarketplace;

  /// No description provided for @appHubAppStores.
  ///
  /// In en, this message translates to:
  /// **'App Stores'**
  String get appHubAppStores;

  /// No description provided for @appHubExploreCuratedScenarios.
  ///
  /// In en, this message translates to:
  /// **'Explore Curated Scenarios'**
  String get appHubExploreCuratedScenarios;

  /// No description provided for @appHubBrowseMarketplace.
  ///
  /// In en, this message translates to:
  /// **'Browse Marketplace'**
  String get appHubBrowseMarketplace;

  /// No description provided for @appHubBulkUpgradedAppS.
  ///
  /// In en, this message translates to:
  /// **'Bulk upgraded {p0} app(s).'**
  String appHubBulkUpgradedAppS(String p0);

  /// No description provided for @appHubAppUpdateSReadySequential.
  ///
  /// In en, this message translates to:
  /// **'{p0} app update(s) ready (sequential bulk upgrade)'**
  String appHubAppUpdateSReadySequential(String p0);

  /// No description provided for @appHubUpgradeAll.
  ///
  /// In en, this message translates to:
  /// **'Upgrade All ({p0})'**
  String appHubUpgradeAll(String p0);

  /// No description provided for @appHubSearchAppsOrPorts.
  ///
  /// In en, this message translates to:
  /// **'Search apps or ports ({p0})…'**
  String appHubSearchAppsOrPorts(String p0);

  /// No description provided for @appHubCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get appHubCollapse;

  /// No description provided for @appHubExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand'**
  String get appHubExpand;

  /// No description provided for @appHubAll.
  ///
  /// In en, this message translates to:
  /// **'All ({p0})'**
  String appHubAll(String p0);

  /// No description provided for @appHubRunning.
  ///
  /// In en, this message translates to:
  /// **'Running ({p0})'**
  String appHubRunning(String p0);

  /// No description provided for @appHubStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped ({p0})'**
  String appHubStopped(String p0);

  /// No description provided for @appHubUpdates.
  ///
  /// In en, this message translates to:
  /// **'Updates ({p0})'**
  String appHubUpdates(String p0);

  /// No description provided for @appHubNoInstalledAppsMatchThe.
  ///
  /// In en, this message translates to:
  /// **'No installed apps match the filter'**
  String get appHubNoInstalledAppsMatchThe;

  /// No description provided for @appHubInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get appHubInstalled;

  /// No description provided for @appHubRunningComposeInstance.
  ///
  /// In en, this message translates to:
  /// **'Running: Compose Instance'**
  String get appHubRunningComposeInstance;

  /// No description provided for @appHubOfficialTruenasCatalog.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Catalog'**
  String get appHubOfficialTruenasCatalog;

  /// No description provided for @appHubCuratedCompose.
  ///
  /// In en, this message translates to:
  /// **'Curated Compose'**
  String get appHubCuratedCompose;

  /// No description provided for @appHubManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get appHubManage;

  /// No description provided for @appHubMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get appHubMore;

  /// No description provided for @appHubInstallNewInstance.
  ///
  /// In en, this message translates to:
  /// **'Install New Instance'**
  String get appHubInstallNewInstance;

  /// No description provided for @appHubAllScenarios.
  ///
  /// In en, this message translates to:
  /// **'All Scenarios'**
  String get appHubAllScenarios;

  /// No description provided for @appHubTruenasOfficial.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Official'**
  String get appHubTruenasOfficial;

  /// No description provided for @appHubOneClickAdaptedInstall.
  ///
  /// In en, this message translates to:
  /// **'One-click adapted install'**
  String get appHubOneClickAdaptedInstall;

  /// No description provided for @appHubInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get appHubInstall;

  /// No description provided for @appHubAdaptInstall.
  ///
  /// In en, this message translates to:
  /// **'Adapt & Install'**
  String get appHubAdaptInstall;

  /// No description provided for @appHubSearchOfficialTruenasSubscribedCommunity.
  ///
  /// In en, this message translates to:
  /// **'Search Official TrueNAS & subscribed community apps…'**
  String get appHubSearchOfficialTruenasSubscribedCommunity;

  /// No description provided for @appHubSyncOfficialCatalog.
  ///
  /// In en, this message translates to:
  /// **'Sync Official Catalog'**
  String get appHubSyncOfficialCatalog;

  /// No description provided for @appHubAllSources.
  ///
  /// In en, this message translates to:
  /// **'All Sources'**
  String get appHubAllSources;

  /// No description provided for @appHubAddStore.
  ///
  /// In en, this message translates to:
  /// **'Add Store'**
  String get appHubAddStore;

  /// No description provided for @appHubAllCategories.
  ///
  /// In en, this message translates to:
  /// **'All Categories'**
  String get appHubAllCategories;

  /// No description provided for @appHubFailedToLoadCatalog.
  ///
  /// In en, this message translates to:
  /// **'Failed to load catalog: {p0}'**
  String appHubFailedToLoadCatalog(String p0);

  /// No description provided for @appHubTruenasOfficialCatalogIsEmpty.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS official catalog is empty (not synced on the NAS yet) and Read-Only mode cannot trigger a catalog sync. Your deployed Custom Compose apps remain visible in \"My Apps\".'**
  String get appHubTruenasOfficialCatalogIsEmpty;

  /// No description provided for @appHubOfficialCatalogIsCurrentlyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Official catalog is currently empty (TrueNAS may not have synced yet or is offline).'**
  String get appHubOfficialCatalogIsCurrentlyEmpty;

  /// No description provided for @appHubNoMatchingAppsFoundTry.
  ///
  /// In en, this message translates to:
  /// **'No matching apps found. Try another keyword.'**
  String get appHubNoMatchingAppsFoundTry;

  /// No description provided for @appHubManageCommunityStores.
  ///
  /// In en, this message translates to:
  /// **'Manage Community Stores'**
  String get appHubManageCommunityStores;

  /// No description provided for @appHubShowMoreRemaining.
  ///
  /// In en, this message translates to:
  /// **'Show More ({p0} remaining)'**
  String appHubShowMoreRemaining(String p0);

  /// No description provided for @appWizConfigureEncryptedRemoteAccessFor.
  ///
  /// In en, this message translates to:
  /// **'Configure encrypted remote access for automatic LAN/Remote failover (Tailscale, ZeroTier, WireGuard, or custom domain).'**
  String get appWizConfigureEncryptedRemoteAccessFor;

  /// No description provided for @appWizBrowseMeshVpns.
  ///
  /// In en, this message translates to:
  /// **'Browse Mesh VPNs'**
  String get appWizBrowseMeshVpns;

  /// No description provided for @appWizBindRemoteAddress.
  ///
  /// In en, this message translates to:
  /// **'Bind Remote Address'**
  String get appWizBindRemoteAddress;

  /// No description provided for @appWizDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get appWizDismiss;

  /// No description provided for @appWizRemoteEndpointCleared.
  ///
  /// In en, this message translates to:
  /// **'Remote endpoint cleared'**
  String get appWizRemoteEndpointCleared;

  /// No description provided for @appWizRemoteEndpointSavedForAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Remote endpoint saved for automatic encrypted failover.'**
  String get appWizRemoteEndpointSavedForAutomatic;

  /// No description provided for @appWizBindRemoteAccessEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Bind Remote Access Endpoint'**
  String get appWizBindRemoteAccessEndpoint;

  /// No description provided for @appWizWorksWithTailscaleZerotierWireguard.
  ///
  /// In en, this message translates to:
  /// **'Works with Tailscale, ZeroTier, WireGuard, DDNS, or reverse proxies — vendor-neutral'**
  String get appWizWorksWithTailscaleZerotierWireguard;

  /// No description provided for @appWizSaveEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Save Endpoint'**
  String get appWizSaveEndpoint;

  /// No description provided for @appWizRemoteHostnameOrVpnIp.
  ///
  /// In en, this message translates to:
  /// **'Remote Hostname or VPN IP (empty to clear)'**
  String get appWizRemoteHostnameOrVpnIp;

  /// No description provided for @appWizEG1008842.
  ///
  /// In en, this message translates to:
  /// **'e.g. 100.88.42.10 or nas.example.com:8443'**
  String get appWizEG1008842;

  /// No description provided for @appWizLeaveBlankToRemoveThe.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to remove the remote endpoint. To deploy a mesh VPN on TrueNAS, pick Tailscale or ZeroTier under Curated → Remote Access.'**
  String get appWizLeaveBlankToRemoveThe;

  /// No description provided for @appWizInstalledSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'{p0} (\"{p1}\") Installed Successfully!'**
  String appWizInstalledSuccessfully(String p0, String p1);

  /// No description provided for @appWizOpenAppNow.
  ///
  /// In en, this message translates to:
  /// **'Open App Now'**
  String get appWizOpenAppNow;

  /// No description provided for @appWizCopiedAppUrl.
  ///
  /// In en, this message translates to:
  /// **'Copied app URL'**
  String get appWizCopiedAppUrl;

  /// No description provided for @appWizCopyUrl.
  ///
  /// In en, this message translates to:
  /// **'Copy URL'**
  String get appWizCopyUrl;

  /// No description provided for @appWizGeneratedInitialCredentialsShownOnce.
  ///
  /// In en, this message translates to:
  /// **'Generated Initial Credentials (shown once — save safely):'**
  String get appWizGeneratedInitialCredentialsShownOnce;

  /// No description provided for @appWizCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get appWizCopy;

  /// No description provided for @appWizCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied {p0}'**
  String appWizCopied(String p0);

  /// No description provided for @appWizNoRollbackVersionsAvailableFor.
  ///
  /// In en, this message translates to:
  /// **'No rollback versions available for this app.'**
  String get appWizNoRollbackVersionsAvailableFor;

  /// No description provided for @appWizSelectRollbackVersion.
  ///
  /// In en, this message translates to:
  /// **'Select Rollback Version ({p0})'**
  String appWizSelectRollbackVersion(String p0);

  /// No description provided for @appWizImagesAreAlreadyUpTo.
  ///
  /// In en, this message translates to:
  /// **'\"{p0}\" images are already up to date.'**
  String appWizImagesAreAlreadyUpTo(String p0);

  /// No description provided for @appWizUpdateReady.
  ///
  /// In en, this message translates to:
  /// **'Update ready'**
  String get appWizUpdateReady;

  /// No description provided for @appWizPort.
  ///
  /// In en, this message translates to:
  /// **'Port {p0}'**
  String appWizPort(String p0);

  /// No description provided for @appWizCompose.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get appWizCompose;

  /// No description provided for @appWizOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official'**
  String get appWizOfficial;

  /// No description provided for @appWizRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get appWizRestart;

  /// No description provided for @appWizUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get appWizUpgrade;

  /// No description provided for @appWizLiveLogs.
  ///
  /// In en, this message translates to:
  /// **'Live Logs'**
  String get appWizLiveLogs;

  /// No description provided for @appWizConfig.
  ///
  /// In en, this message translates to:
  /// **'Config'**
  String get appWizConfig;

  /// No description provided for @appWizEditYaml.
  ///
  /// In en, this message translates to:
  /// **'Edit YAML'**
  String get appWizEditYaml;

  /// No description provided for @appWizRollback.
  ///
  /// In en, this message translates to:
  /// **'Rollback'**
  String get appWizRollback;

  /// No description provided for @appWizToCustom.
  ///
  /// In en, this message translates to:
  /// **'To Custom'**
  String get appWizToCustom;

  /// No description provided for @appWizCheckImages.
  ///
  /// In en, this message translates to:
  /// **'Check Images'**
  String get appWizCheckImages;

  /// No description provided for @appWizOnlyHttpAndHttpsUrls.
  ///
  /// In en, this message translates to:
  /// **'Only http:// and https:// URLs are allowed.'**
  String get appWizOnlyHttpAndHttpsUrls;

  /// No description provided for @appWizSaveUrl.
  ///
  /// In en, this message translates to:
  /// **'Save URL'**
  String get appWizSaveUrl;

  /// No description provided for @appWizBlockedAutomaticAclMutationOn.
  ///
  /// In en, this message translates to:
  /// **'Blocked automatic ACL mutation on Read-Only Protected dataset. Pick a writable space instead.'**
  String get appWizBlockedAutomaticAclMutationOn;

  /// No description provided for @appWizImage.
  ///
  /// In en, this message translates to:
  /// **'Image: {p0}'**
  String appWizImage(String p0);

  /// No description provided for @appWizEnableGpuHardwareAccelerationOpenvino.
  ///
  /// In en, this message translates to:
  /// **'Enable GPU Hardware Acceleration (OpenVINO ML + /dev/dri)'**
  String get appWizEnableGpuHardwareAccelerationOpenvino;

  /// No description provided for @appWizEnterAValidTailscaleMagicdns.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Tailscale MagicDNS hostname or 100.x IP.'**
  String get appWizEnterAValidTailscaleMagicdns;

  /// No description provided for @appWizReachableMs.
  ///
  /// In en, this message translates to:
  /// **'Reachable: {p0}:{p1} ({p2} ms)'**
  String appWizReachableMs(String p0, String p1, String p2);

  /// No description provided for @appWizCouldNotReachVerifyTailscale.
  ///
  /// In en, this message translates to:
  /// **'Could not reach {p0}:{p1}: verify Tailscale is active on this device and NAS.'**
  String appWizCouldNotReachVerifyTailscale(String p0, String p1);

  /// No description provided for @appWiz1DeployOnNas.
  ///
  /// In en, this message translates to:
  /// **'1. Deploy on NAS'**
  String get appWiz1DeployOnNas;

  /// No description provided for @appWiz2BindRemoteAddress.
  ///
  /// In en, this message translates to:
  /// **'2. Bind Remote Address'**
  String get appWiz2BindRemoteAddress;

  /// No description provided for @appWizGenerateAReusableAuthKey.
  ///
  /// In en, this message translates to:
  /// **'Generate a Reusable Auth Key (a revocable join key for your NAS) in the Tailscale console, paste it below, and deploy.'**
  String get appWizGenerateAReusableAuthKey;

  /// No description provided for @appWizOpenTailscaleKeysConsole.
  ///
  /// In en, this message translates to:
  /// **'Open Tailscale Keys Console'**
  String get appWizOpenTailscaleKeysConsole;

  /// No description provided for @appWizPasteTheTskeyAuthKey.
  ///
  /// In en, this message translates to:
  /// **'Paste the tskey-auth-... key generated with Reusable enabled.'**
  String get appWizPasteTheTskeyAuthKey;

  /// No description provided for @appWizDisplayHostnameForThisNas.
  ///
  /// In en, this message translates to:
  /// **'Display hostname for this NAS inside your Tailscale network.'**
  String get appWizDisplayHostnameForThisNas;

  /// No description provided for @appWizOptionalRouteMobileLaptopTraffic.
  ///
  /// In en, this message translates to:
  /// **'Optional: route mobile/laptop traffic through your home NAS when away.'**
  String get appWizOptionalRouteMobileLaptopTraffic;

  /// No description provided for @appWizEnterTheNasMagicdnsName.
  ///
  /// In en, this message translates to:
  /// **'Enter the NAS MagicDNS name (e.g. truenas.tailxxxx.ts.net) or 100.x IP from Tailscale. PoolDeck will automatically fail over to it away from home.'**
  String get appWizEnterTheNasMagicdnsName;

  /// No description provided for @appWizNextBindAddress.
  ///
  /// In en, this message translates to:
  /// **'Next: Bind Address'**
  String get appWizNextBindAddress;

  /// No description provided for @appWizBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get appWizBack;

  /// No description provided for @appWizTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get appWizTest;

  /// No description provided for @appWizNoteUsingPlaintextLanHttp.
  ///
  /// In en, this message translates to:
  /// **'Note: Using plaintext LAN HTTP for Syncthing GUI. Enable HTTPS (TOFU) above if TLS is enabled in Syncthing.'**
  String get appWizNoteUsingPlaintextLanHttp;

  /// No description provided for @appWizSharedFolderId.
  ///
  /// In en, this message translates to:
  /// **'Shared Folder ID: '**
  String get appWizSharedFolderId;

  /// No description provided for @appWizCustomSharedFolderIdMust.
  ///
  /// In en, this message translates to:
  /// **'Custom Shared Folder ID (must match peer)'**
  String get appWizCustomSharedFolderIdMust;

  /// No description provided for @cmpEnterValidComposeYamlFirst.
  ///
  /// In en, this message translates to:
  /// **'Enter valid Compose YAML first.'**
  String get cmpEnterValidComposeYamlFirst;

  /// No description provided for @cmpHighRiskPermissionsDetectedTick.
  ///
  /// In en, this message translates to:
  /// **'High-risk permissions detected. Tick the risk acknowledgement checkbox first.'**
  String get cmpHighRiskPermissionsDetectedTick;

  /// No description provided for @cmpAdaptedForTruenasAndDeployed.
  ///
  /// In en, this message translates to:
  /// **'Adapted for TrueNAS and deployed. Open Live Logs to monitor startup.'**
  String get cmpAdaptedForTruenasAndDeployed;

  /// No description provided for @cmpAdaptInstall.
  ///
  /// In en, this message translates to:
  /// **'Adapt & Install: {p0}'**
  String cmpAdaptInstall(String p0);

  /// No description provided for @cmpImportDockerCompose.
  ///
  /// In en, this message translates to:
  /// **'Import Docker Compose'**
  String get cmpImportDockerCompose;

  /// No description provided for @cmpPasteAnyStandardDockerCompose.
  ///
  /// In en, this message translates to:
  /// **'Paste any standard docker-compose.yml (including CasaOS / LinuxServer x-casaos manifests). PoolDeck automatically runs 4 TrueNAS adaptation & security lint rules.'**
  String get cmpPasteAnyStandardDockerCompose;

  /// No description provided for @cmpAnalyzeAdapt.
  ///
  /// In en, this message translates to:
  /// **'Analyze & Adapt'**
  String get cmpAnalyzeAdapt;

  /// No description provided for @cmpDetectedDockerComposeIncludeExternal.
  ///
  /// In en, this message translates to:
  /// **'Detected Docker Compose include ({p0} external file(s)): include directives are preserved verbatim; services inside external files are managed at those host paths.'**
  String cmpDetectedDockerComposeIncludeExternal(String p0);

  /// No description provided for @cmpStoragePathAdaptation.
  ///
  /// In en, this message translates to:
  /// **'Storage Path Adaptation'**
  String get cmpStoragePathAdaptation;

  /// No description provided for @cmpDockerNamedVolume.
  ///
  /// In en, this message translates to:
  /// **'Docker Named Volume ({p0})'**
  String cmpDockerNamedVolume(String p0);

  /// No description provided for @cmpBindToPooldeckSharedSpace.
  ///
  /// In en, this message translates to:
  /// **'Bind to PoolDeck Shared Space (/mnt/...)'**
  String get cmpBindToPooldeckSharedSpace;

  /// No description provided for @cmpKeepOriginalMntPath.
  ///
  /// In en, this message translates to:
  /// **'Keep original /mnt/ path'**
  String get cmpKeepOriginalMntPath;

  /// No description provided for @cmpTargetSharedSpace.
  ///
  /// In en, this message translates to:
  /// **'Target Shared Space'**
  String get cmpTargetSharedSpace;

  /// No description provided for @cmpPortCollisionCheck.
  ///
  /// In en, this message translates to:
  /// **'Port Collision Check'**
  String get cmpPortCollisionCheck;

  /// No description provided for @cmpOriginalPortIsPrivileged1024.
  ///
  /// In en, this message translates to:
  /// **'Original port {p0} is privileged (<1024) or collided with an app/TrueNAS reserved port; suggested free port {p1}'**
  String cmpOriginalPortIsPrivileged1024(String p0, String p1);

  /// No description provided for @cmpSwitchToTruenasApps568.
  ///
  /// In en, this message translates to:
  /// **'Switch to TrueNAS apps (568:568) & grant mount ACL'**
  String get cmpSwitchToTruenasApps568;

  /// No description provided for @cmpSecurityLinterReport.
  ///
  /// In en, this message translates to:
  /// **'Security Linter Report'**
  String get cmpSecurityLinterReport;

  /// No description provided for @cmpIUnderstandTheseHighRisk.
  ///
  /// In en, this message translates to:
  /// **'I understand these high-risk permissions and trust this image source'**
  String get cmpIUnderstandTheseHighRisk;

  /// No description provided for @cmpNoticeUnresolvedPlaceholderVariables.
  ///
  /// In en, this message translates to:
  /// **'Notice: Unresolved placeholder variables ({p0})'**
  String cmpNoticeUnresolvedPlaceholderVariables(String p0);

  /// No description provided for @cmpThisTemplateReferencesVariablesWithout.
  ///
  /// In en, this message translates to:
  /// **'This template references variables without defaults: {p0}. TrueNAS will expand them to empty strings unless you fill them in the Final YAML below before deploying.'**
  String cmpThisTemplateReferencesVariablesWithout(String p0);

  /// No description provided for @cmpOpenFinalYamlToFill.
  ///
  /// In en, this message translates to:
  /// **'Open Final YAML to Fill'**
  String get cmpOpenFinalYamlToFill;

  /// No description provided for @cmpInspectEditFinalTruenasYaml.
  ///
  /// In en, this message translates to:
  /// **'Inspect / Edit Final TrueNAS YAML'**
  String get cmpInspectEditFinalTruenasYaml;

  /// No description provided for @cmpPreviewDeploy.
  ///
  /// In en, this message translates to:
  /// **'Preview & Deploy'**
  String get cmpPreviewDeploy;

  /// No description provided for @vaultReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-Only'**
  String get vaultReadOnly;

  /// No description provided for @vaultAuthenticateToUnlockFullManagement.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to unlock Full Management for TrueNAS'**
  String get vaultAuthenticateToUnlockFullManagement;

  /// No description provided for @vaultBiometricAuthenticationFailedStayingIn.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication failed. Staying in Read-Only Mode.'**
  String get vaultBiometricAuthenticationFailedStayingIn;

  /// No description provided for @vaultServerEnforcedReadOnlySession.
  ///
  /// In en, this message translates to:
  /// **'Server-enforced Read-Only session requires re-authenticating to unlock Full Management.'**
  String get vaultServerEnforcedReadOnlySession;

  /// No description provided for @vaultSavedOfficialBackupSha256.
  ///
  /// In en, this message translates to:
  /// **'Saved official backup \"{p0}\" ({p1}{p2}, SHA-256: {p3}…)'**
  String vaultSavedOfficialBackupSha256(
    String p0,
    String p1,
    String p2,
    String p3,
  );

  /// No description provided for @vaultAuthenticateToExportATruenas.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to export a TrueNAS config backup containing keys'**
  String get vaultAuthenticateToExportATruenas;

  /// No description provided for @vaultBiometricAuthenticationFailedExportCancel.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication failed. Export cancelled.'**
  String get vaultBiometricAuthenticationFailedExportCancel;

  /// No description provided for @vaultExportedViaSystemFilePicker.
  ///
  /// In en, this message translates to:
  /// **'Exported \"{p0}\" via system file picker.'**
  String vaultExportedViaSystemFilePicker(String p0);

  /// No description provided for @vaultExportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export Backup'**
  String get vaultExportBackup;

  /// No description provided for @vaultExportedOfficialBackupTo.
  ///
  /// In en, this message translates to:
  /// **'Exported official backup to: {p0}'**
  String vaultExportedOfficialBackupTo(String p0);

  /// No description provided for @vaultUploadedToTruenasSystemWill.
  ///
  /// In en, this message translates to:
  /// **'Uploaded \"{p0}\" to TrueNAS; system will reboot to apply config'**
  String vaultUploadedToTruenasSystemWill(String p0);

  /// No description provided for @vaultSubmittedOfficialConfigUploadRestore.
  ///
  /// In en, this message translates to:
  /// **'Submitted official config.upload restore for \"{p0}\"; TrueNAS is rebooting.'**
  String vaultSubmittedOfficialConfigUploadRestore(String p0);

  /// No description provided for @vaultSelectConfigArchive.
  ///
  /// In en, this message translates to:
  /// **'Select Config Archive'**
  String get vaultSelectConfigArchive;

  /// No description provided for @vaultConfigArchiveExceeds50Mb.
  ///
  /// In en, this message translates to:
  /// **'Config archive exceeds 50 MB limit.'**
  String get vaultConfigArchiveExceeds50Mb;

  /// No description provided for @vaultRestoreTruenasConfigFromFile.
  ///
  /// In en, this message translates to:
  /// **'Restore TrueNAS Config from File (.tar / .db)'**
  String get vaultRestoreTruenasConfigFromFile;

  /// No description provided for @vaultLocalConfigArchivePath.
  ///
  /// In en, this message translates to:
  /// **'Local Config Archive Path'**
  String get vaultLocalConfigArchivePath;

  /// No description provided for @vaultContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get vaultContinue;

  /// No description provided for @vaultConfigBackupFileNotFound.
  ///
  /// In en, this message translates to:
  /// **'Config backup file not found: {p0}'**
  String vaultConfigBackupFileNotFound(String p0);

  /// No description provided for @vaultDeleteLocalBackup.
  ///
  /// In en, this message translates to:
  /// **'Delete Local Backup?'**
  String get vaultDeleteLocalBackup;

  /// No description provided for @vaultPermanentlyDeleteFromYourLocal.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete \"{p0}\" from your local vault? Your running TrueNAS configuration is unaffected.'**
  String vaultPermanentlyDeleteFromYourLocal(String p0);

  /// No description provided for @vaultDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get vaultDelete;

  /// No description provided for @vaultDeletedLocalBackup.
  ///
  /// In en, this message translates to:
  /// **'Deleted local backup \"{p0}\".'**
  String vaultDeletedLocalBackup(String p0);

  /// No description provided for @vaultCapturedDeclarativeAuditSnapshotPools.
  ///
  /// In en, this message translates to:
  /// **'Captured declarative audit snapshot ({p0} pools, {p1} spaces, {p2} apps).'**
  String vaultCapturedDeclarativeAuditSnapshotPools(
    String p0,
    String p1,
    String p2,
  );

  /// No description provided for @vaultAes256Gcm.
  ///
  /// In en, this message translates to:
  /// **'AES-256-GCM'**
  String get vaultAes256Gcm;

  /// No description provided for @vaultUnencryptedDb.
  ///
  /// In en, this message translates to:
  /// **'Unencrypted DB'**
  String get vaultUnencryptedDb;

  /// No description provided for @vaultNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get vaultNote;

  /// No description provided for @vaultEditNote.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get vaultEditNote;

  /// No description provided for @vaultRestoreThisBackupConfigUpload.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup (config.upload)'**
  String get vaultRestoreThisBackupConfigUpload;

  /// No description provided for @vaultExportToFile.
  ///
  /// In en, this message translates to:
  /// **'Export to file'**
  String get vaultExportToFile;

  /// No description provided for @vaultDeleteBackup.
  ///
  /// In en, this message translates to:
  /// **'Delete backup'**
  String get vaultDeleteBackup;

  /// No description provided for @vaultNoteThisBacksUpTruenas.
  ///
  /// In en, this message translates to:
  /// **'Note: This backs up TrueNAS OS settings & accounts (a few MB), not your photos/files. Use \"Storage -> Backup / Data Protection\" for file backups.'**
  String get vaultNoteThisBacksUpTruenas;

  /// No description provided for @vaultBackUpYourPoolsShared.
  ///
  /// In en, this message translates to:
  /// **'Back up your pools, Shared Spaces, family accounts, and settings in one click using the official TrueNAS backup format. Restore cleanly on any fresh TrueNAS install.'**
  String get vaultBackUpYourPoolsShared;

  /// No description provided for @vaultAlsoBackUpSavedCredentials.
  ///
  /// In en, this message translates to:
  /// **'Also back up saved credentials & encrypted pool keys (recommended)'**
  String get vaultAlsoBackUpSavedCredentials;

  /// No description provided for @vaultOsKeychainIsUnavailableVolatile.
  ///
  /// In en, this message translates to:
  /// **'OS Keychain is unavailable (volatile session): encrypted secret backups are blocked so you never create an archive that cannot be decrypted after restart. Restore your OS Keychain or use Direct Save to File.'**
  String get vaultOsKeychainIsUnavailableVolatile;

  /// No description provided for @vaultContainsPasswordSecretseedZfsPool.
  ///
  /// In en, this message translates to:
  /// **'Contains password secretseed & ZFS pool keys: automatically encrypted at rest with Keychain-backed AES-256-GCM (PDV2, 0600 .tar.pdenc). Use \"Export to file\" below to decrypt into a native TrueNAS .tar archive for cross-device recovery.'**
  String get vaultContainsPasswordSecretseedZfsPool;

  /// No description provided for @vaultThisBackupIncludesSensitiveKeys.
  ///
  /// In en, this message translates to:
  /// **'This backup includes sensitive keys and is automatically encrypted on this device. Tip: to recover even if this computer is replaced, click \"Export to file\" below to save a decrypted archive onto an offline USB drive.'**
  String get vaultThisBackupIncludesSensitiveKeys;

  /// No description provided for @vaultClientReadOnlyInspectionMode.
  ///
  /// In en, this message translates to:
  /// **'Client Read-Only Inspection Mode is active: tap the Read-Only badge in the top bar to unlock Full Management before downloading official config archives.'**
  String get vaultClientReadOnlyInspectionMode;

  /// No description provided for @vaultRestoreFromLocalFileDb.
  ///
  /// In en, this message translates to:
  /// **'Restore from Local File (.db / .tar)'**
  String get vaultRestoreFromLocalFileDb;

  /// No description provided for @vaultHomeSafetyCheckConfigHistory.
  ///
  /// In en, this message translates to:
  /// **'Home Safety Check & Config History'**
  String get vaultHomeSafetyCheckConfigHistory;

  /// No description provided for @vaultSaveConfigCheckpoint.
  ///
  /// In en, this message translates to:
  /// **'Save Config Checkpoint'**
  String get vaultSaveConfigCheckpoint;

  /// No description provided for @vaultChangeHistory.
  ///
  /// In en, this message translates to:
  /// **'Change History'**
  String get vaultChangeHistory;

  /// No description provided for @vaultApps.
  ///
  /// In en, this message translates to:
  /// **'Apps {p0}'**
  String vaultApps(String p0);

  /// No description provided for @vaultVms.
  ///
  /// In en, this message translates to:
  /// **'VMs {p0}'**
  String vaultVms(String p0);

  /// No description provided for @vaultNics.
  ///
  /// In en, this message translates to:
  /// **'NICs {p0}'**
  String vaultNics(String p0);

  /// No description provided for @vaultCron.
  ///
  /// In en, this message translates to:
  /// **'Cron {p0}'**
  String vaultCron(String p0);

  /// No description provided for @vaultScripts.
  ///
  /// In en, this message translates to:
  /// **'Scripts {p0}'**
  String vaultScripts(String p0);

  /// No description provided for @vaultSaveAConfigCheckpointFirst.
  ///
  /// In en, this message translates to:
  /// **'Save a config checkpoint first to compare changes across pools, spaces, VMs, NICs, cron jobs, scripts, and custom apps over time.'**
  String get vaultSaveAConfigCheckpointFirst;

  /// No description provided for @vaultReviewOnly.
  ///
  /// In en, this message translates to:
  /// **'Review Only'**
  String get vaultReviewOnly;

  /// No description provided for @vaultIgnored.
  ///
  /// In en, this message translates to:
  /// **'Ignored ({p0})'**
  String vaultIgnored(String p0);

  /// No description provided for @vaultDeepScan.
  ///
  /// In en, this message translates to:
  /// **'Deep scan…'**
  String get vaultDeepScan;

  /// No description provided for @vaultCollapseAll.
  ///
  /// In en, this message translates to:
  /// **'Collapse All'**
  String get vaultCollapseAll;

  /// No description provided for @vaultExpandAll.
  ///
  /// In en, this message translates to:
  /// **'Expand All'**
  String get vaultExpandAll;

  /// No description provided for @vaultRescanDeepAuditChecks.
  ///
  /// In en, this message translates to:
  /// **'Rescan deep audit checks'**
  String get vaultRescanDeepAuditChecks;

  /// No description provided for @vaultNoItemsRequiringAttentionUnder.
  ///
  /// In en, this message translates to:
  /// **'No items requiring attention under the current filter!'**
  String get vaultNoItemsRequiringAttentionUnder;

  /// No description provided for @vaultPassedToReview.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} passed • {p2} to review'**
  String vaultPassedToReview(String p0, String p1, String p2);

  /// No description provided for @vaultAllChecksPassed.
  ///
  /// In en, this message translates to:
  /// **'All {p0} checks passed'**
  String vaultAllChecksPassed(String p0);

  /// No description provided for @vaultAdded.
  ///
  /// In en, this message translates to:
  /// **'ADDED'**
  String get vaultAdded;

  /// No description provided for @vaultRemoved.
  ///
  /// In en, this message translates to:
  /// **'REMOVED'**
  String get vaultRemoved;

  /// No description provided for @vaultChanged.
  ///
  /// In en, this message translates to:
  /// **'CHANGED'**
  String get vaultChanged;

  /// No description provided for @vaultReview.
  ///
  /// In en, this message translates to:
  /// **'REVIEW'**
  String get vaultReview;

  /// No description provided for @vaultOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get vaultOk;

  /// No description provided for @vaultCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current: {p0}'**
  String vaultCurrent(String p0);

  /// No description provided for @vaultAndMore.
  ///
  /// In en, this message translates to:
  /// **'…and {p0} more'**
  String vaultAndMore(String p0);

  /// No description provided for @vaultBeforeTarget.
  ///
  /// In en, this message translates to:
  /// **'Before / Target: {p0}'**
  String vaultBeforeTarget(String p0);

  /// No description provided for @vaultUnignore.
  ///
  /// In en, this message translates to:
  /// **'Unignore'**
  String get vaultUnignore;

  /// No description provided for @vaultIgnore.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get vaultIgnore;

  /// No description provided for @vaultOpenTruenasPage.
  ///
  /// In en, this message translates to:
  /// **'Open TrueNAS Page'**
  String get vaultOpenTruenasPage;

  /// No description provided for @vaultExportOfficialConfigBackup.
  ///
  /// In en, this message translates to:
  /// **'Export Official Config Backup'**
  String get vaultExportOfficialConfigBackup;

  /// No description provided for @vaultSecurityNoticeTheExportedTar.
  ///
  /// In en, this message translates to:
  /// **'Security notice: The exported .tar file will be decrypted to the native TrueNAS archive format (containing secretseed & pool keys). Store it offline safely.'**
  String get vaultSecurityNoticeTheExportedTar;

  /// No description provided for @vaultDestinationPath.
  ///
  /// In en, this message translates to:
  /// **'Destination Path'**
  String get vaultDestinationPath;

  /// No description provided for @vaultDecryptExport.
  ///
  /// In en, this message translates to:
  /// **'Decrypt & Export'**
  String get vaultDecryptExport;

  /// No description provided for @vaultTargetItem.
  ///
  /// In en, this message translates to:
  /// **'Target Item'**
  String get vaultTargetItem;

  /// No description provided for @connApiKey.
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get connApiKey;

  /// No description provided for @connKeychainPassword.
  ///
  /// In en, this message translates to:
  /// **'Keychain password'**
  String get connKeychainPassword;

  /// No description provided for @connSessionPassword.
  ///
  /// In en, this message translates to:
  /// **'Session password'**
  String get connSessionPassword;

  /// No description provided for @connConnectTo.
  ///
  /// In en, this message translates to:
  /// **'Connect to {p0}'**
  String connConnectTo(String p0);

  /// No description provided for @connAddTruenasServer.
  ///
  /// In en, this message translates to:
  /// **'Add TrueNAS Server'**
  String get connAddTruenasServer;

  /// No description provided for @connConnectDirectlyToTruenasWith.
  ///
  /// In en, this message translates to:
  /// **'Connect directly to TrueNAS with your choice of credential storage'**
  String get connConnectDirectlyToTruenasWith;

  /// No description provided for @connHighRiskPlaintextCredentialTransmission.
  ///
  /// In en, this message translates to:
  /// **'High Risk: Plaintext Credential Transmission'**
  String get connHighRiskPlaintextCredentialTransmission;

  /// No description provided for @connTargetIsOutsidePrivateLan.
  ///
  /// In en, this message translates to:
  /// **'Target \"{p0}\" is outside private LAN/Tailscale ranges and HTTPS/WSS is disabled. Your password or API key would be sent in plaintext.'**
  String connTargetIsOutsidePrivateLan(String p0);

  /// No description provided for @connIConfirmThisHostRuns.
  ///
  /// In en, this message translates to:
  /// **'I confirm this host runs over a trusted private tunnel and accept the risk'**
  String get connIConfirmThisHostRuns;

  /// No description provided for @connContinuePlaintext.
  ///
  /// In en, this message translates to:
  /// **'Continue Plaintext'**
  String get connContinuePlaintext;

  /// No description provided for @connSwitchToWss.
  ///
  /// In en, this message translates to:
  /// **'Switch to WSS'**
  String get connSwitchToWss;

  /// No description provided for @connTapToScanLocalLan.
  ///
  /// In en, this message translates to:
  /// **'Tap to scan local LAN'**
  String get connTapToScanLocalLan;

  /// No description provided for @connFoundDeviceS.
  ///
  /// In en, this message translates to:
  /// **'Found {p0} device(s)'**
  String connFoundDeviceS(String p0);

  /// No description provided for @connFullAdmin.
  ///
  /// In en, this message translates to:
  /// **'Full Admin'**
  String get connFullAdmin;

  /// No description provided for @connHttpsEncryptedByDefaultExpand.
  ///
  /// In en, this message translates to:
  /// **'HTTPS encrypted by default · Expand for Remote URL or HTTP'**
  String get connHttpsEncryptedByDefaultExpand;

  /// No description provided for @connRemoteAddressOptionalVpnIp.
  ///
  /// In en, this message translates to:
  /// **'Remote Address (Optional — VPN IP / Domain / DDNS)'**
  String get connRemoteAddressOptionalVpnIp;

  /// No description provided for @connEG100XX.
  ///
  /// In en, this message translates to:
  /// **'e.g. 100.x.x.x or nas.example.com:8443'**
  String get connEG100XX;

  /// No description provided for @connCredentialPersistence.
  ///
  /// In en, this message translates to:
  /// **'Credential Persistence'**
  String get connCredentialPersistence;

  /// No description provided for @connHideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get connHideDetails;

  /// No description provided for @connCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare'**
  String get connCompare;

  /// No description provided for @connDeviceKeyRec.
  ///
  /// In en, this message translates to:
  /// **'Device Key (Rec.)'**
  String get connDeviceKeyRec;

  /// No description provided for @connSavePassword.
  ///
  /// In en, this message translates to:
  /// **'Save Password'**
  String get connSavePassword;

  /// No description provided for @connSessionOnly.
  ///
  /// In en, this message translates to:
  /// **'Session Only'**
  String get connSessionOnly;

  /// No description provided for @connIssueDeviceApiKeyRecommended.
  ///
  /// In en, this message translates to:
  /// **'Issue Device API Key (Recommended)'**
  String get connIssueDeviceApiKeyRecommended;

  /// No description provided for @connFullAdminOnlyReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Full Admin only (Read-Only never mints keys).'**
  String get connFullAdminOnlyReadOnly;

  /// No description provided for @connMintsARevocableDeviceKey.
  ///
  /// In en, this message translates to:
  /// **'Mints a revocable device key in OS Keychain without storing password.'**
  String get connMintsARevocableDeviceKey;

  /// No description provided for @connSavePasswordInOsKeychain.
  ///
  /// In en, this message translates to:
  /// **'Save Password in OS Keychain'**
  String get connSavePasswordInOsKeychain;

  /// No description provided for @connOsKeychainUnavailable.
  ///
  /// In en, this message translates to:
  /// **'OS Keychain unavailable.'**
  String get connOsKeychainUnavailable;

  /// No description provided for @connEncryptedInOsKeychainWithout.
  ///
  /// In en, this message translates to:
  /// **'Encrypted in OS Keychain without minting an API key.'**
  String get connEncryptedInOsKeychainWithout;

  /// No description provided for @connThisSessionOnlyDoNot.
  ///
  /// In en, this message translates to:
  /// **'This Session Only (Do Not Save)'**
  String get connThisSessionOnlyDoNot;

  /// No description provided for @connKeptInMemoryForBackground.
  ///
  /// In en, this message translates to:
  /// **'Kept in memory for background resume and cleared on exit.'**
  String get connKeptInMemoryForBackground;

  /// No description provided for @connActivePolicyPasswordEncryptedIn.
  ///
  /// In en, this message translates to:
  /// **'Active policy: password encrypted in OS Keychain (no API key).'**
  String get connActivePolicyPasswordEncryptedIn;

  /// No description provided for @connActivePolicyInMemorySession.
  ///
  /// In en, this message translates to:
  /// **'Active policy: in-memory session only (no API key, cleared on exit).'**
  String get connActivePolicyInMemorySession;

  /// No description provided for @connRememberThisApiKeyIn.
  ///
  /// In en, this message translates to:
  /// **'Remember this API key in OS Keychain'**
  String get connRememberThisApiKeyIn;

  /// No description provided for @connOsKeychainUnavailableSessionOnly.
  ///
  /// In en, this message translates to:
  /// **'OS Keychain unavailable — session-only'**
  String get connOsKeychainUnavailableSessionOnly;

  /// No description provided for @connSavedSecurelyFor1Tap.
  ///
  /// In en, this message translates to:
  /// **'Saved securely for 1-tap reconnect'**
  String get connSavedSecurelyFor1Tap;

  /// No description provided for @connVolatileSessionOnlyWipedOn.
  ///
  /// In en, this message translates to:
  /// **'Volatile session-only — wiped on exit'**
  String get connVolatileSessionOnlyWipedOn;

  /// No description provided for @connSignInTo.
  ///
  /// In en, this message translates to:
  /// **'Sign in to {p0}'**
  String connSignInTo(String p0);

  /// No description provided for @connUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get connUsername;

  /// No description provided for @connConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connConnect;

  /// No description provided for @connLanAddressCannotBeEmpty.
  ///
  /// In en, this message translates to:
  /// **'LAN address cannot be empty.'**
  String get connLanAddressCannotBeEmpty;

  /// No description provided for @connInvalidLanAddressEnterAn.
  ///
  /// In en, this message translates to:
  /// **'Invalid LAN address. Enter an IP, hostname, or host:port.'**
  String get connInvalidLanAddressEnterAn;

  /// No description provided for @connInvalidRemoteAddressCheckThe.
  ///
  /// In en, this message translates to:
  /// **'Invalid remote address. Check the host/port or leave empty.'**
  String get connInvalidRemoteAddressCheckThe;

  /// No description provided for @connEnterTheNewPasswordTo.
  ///
  /// In en, this message translates to:
  /// **'Enter the new password to save.'**
  String get connEnterTheNewPasswordTo;

  /// No description provided for @connEnterTheNewApiKey.
  ///
  /// In en, this message translates to:
  /// **'Enter the new API key to save.'**
  String get connEnterTheNewApiKey;

  /// No description provided for @connEditTruenasServer.
  ///
  /// In en, this message translates to:
  /// **'Edit TrueNAS Server'**
  String get connEditTruenasServer;

  /// No description provided for @connSaveReconnect.
  ///
  /// In en, this message translates to:
  /// **'Save & Reconnect'**
  String get connSaveReconnect;

  /// No description provided for @connSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get connSave;

  /// No description provided for @connDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Display Name'**
  String get connDisplayName;

  /// No description provided for @connEGHomeTruenas.
  ///
  /// In en, this message translates to:
  /// **'e.g. Home TrueNAS'**
  String get connEGHomeTruenas;

  /// No description provided for @connLanAddressHostOrHost.
  ///
  /// In en, this message translates to:
  /// **'LAN Address (host or host:port)'**
  String get connLanAddressHostOrHost;

  /// No description provided for @connOptionalRemoteAddressClearTo.
  ///
  /// In en, this message translates to:
  /// **'Optional Remote Address (clear to remove)'**
  String get connOptionalRemoteAddressClearTo;

  /// No description provided for @connUseEncryptedTlsHttpsWss.
  ///
  /// In en, this message translates to:
  /// **'Use Encrypted TLS (HTTPS / WSS)'**
  String get connUseEncryptedTlsHttpsWss;

  /// No description provided for @connAndroidEnforcesEncryptedWssTofu.
  ///
  /// In en, this message translates to:
  /// **'Android enforces encrypted WSS + TOFU pinning.'**
  String get connAndroidEnforcesEncryptedWssTofu;

  /// No description provided for @connStartInReadOnlyMode.
  ///
  /// In en, this message translates to:
  /// **'Start in Read-Only Mode by default'**
  String get connStartInReadOnlyMode;

  /// No description provided for @connLocksWriteRpcsOnConnect.
  ///
  /// In en, this message translates to:
  /// **'Locks write RPCs on connect until you explicitly unlock Full Management.'**
  String get connLocksWriteRpcsOnConnect;

  /// No description provided for @connStoredCredentialsCurrent.
  ///
  /// In en, this message translates to:
  /// **'Stored Credentials (Current: {p0})'**
  String connStoredCredentialsCurrent(String p0);

  /// No description provided for @connKeepExistingStoredCredentials.
  ///
  /// In en, this message translates to:
  /// **'Keep existing stored credentials'**
  String get connKeepExistingStoredCredentials;

  /// No description provided for @connSaveANewPasswordTo.
  ///
  /// In en, this message translates to:
  /// **'Save a new password to OS Keychain'**
  String get connSaveANewPasswordTo;

  /// No description provided for @connReplaceWithANewApi.
  ///
  /// In en, this message translates to:
  /// **'Replace with a new API Key (OS Keychain)'**
  String get connReplaceWithANewApi;

  /// No description provided for @connClearSavedCredentialsSessionOnly.
  ///
  /// In en, this message translates to:
  /// **'Clear saved credentials (session-only)'**
  String get connClearSavedCredentialsSessionOnly;

  /// No description provided for @connNewPasswordOsKeychain.
  ///
  /// In en, this message translates to:
  /// **'New Password (OS Keychain)'**
  String get connNewPasswordOsKeychain;

  /// No description provided for @connNewApiKeyEG.
  ///
  /// In en, this message translates to:
  /// **'New API Key (e.g. 1-xxxx...)'**
  String get connNewApiKeyEG;

  /// No description provided for @connNoteNameAndRemoteFailover.
  ///
  /// In en, this message translates to:
  /// **'Note: Name and remote failover address apply immediately; LAN address, port, TLS, or credential changes take effect after reconnecting.'**
  String get connNoteNameAndRemoteFailover;

  /// No description provided for @uiLiveLogs.
  ///
  /// In en, this message translates to:
  /// **'{p0} Live Logs'**
  String uiLiveLogs(String p0);

  /// No description provided for @uiNoActiveContainerInstancesDetected.
  ///
  /// In en, this message translates to:
  /// **'No active container instances detected (ensure the app is running).'**
  String get uiNoActiveContainerInstancesDetected;

  /// No description provided for @uiContainerInstance.
  ///
  /// In en, this message translates to:
  /// **'Container Instance'**
  String get uiContainerInstance;

  /// No description provided for @uiFilterLogLines.
  ///
  /// In en, this message translates to:
  /// **'Filter log lines...'**
  String get uiFilterLogLines;

  /// No description provided for @uiPauseAutoScroll.
  ///
  /// In en, this message translates to:
  /// **'Pause auto-scroll'**
  String get uiPauseAutoScroll;

  /// No description provided for @uiResumeAutoScroll.
  ///
  /// In en, this message translates to:
  /// **'Resume auto-scroll'**
  String get uiResumeAutoScroll;

  /// No description provided for @uiClearView.
  ///
  /// In en, this message translates to:
  /// **'Clear view'**
  String get uiClearView;

  /// No description provided for @uiCopyVisibleLogs.
  ///
  /// In en, this message translates to:
  /// **'Copy visible logs'**
  String get uiCopyVisibleLogs;

  /// No description provided for @uiCopiedLogLines.
  ///
  /// In en, this message translates to:
  /// **'Copied {p0} log lines'**
  String uiCopiedLogLines(String p0);

  /// No description provided for @uiWaitingForContainerLogStream.
  ///
  /// In en, this message translates to:
  /// **'Waiting for container log stream...'**
  String get uiWaitingForContainerLogStream;

  /// No description provided for @uiOpenInTruenas.
  ///
  /// In en, this message translates to:
  /// **'Open in TrueNAS'**
  String get uiOpenInTruenas;

  /// No description provided for @uiClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get uiClose;

  /// No description provided for @devOpsDisconnectFromNas.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from NAS'**
  String get devOpsDisconnectFromNas;

  /// No description provided for @devOpsDisconnectFrom.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from \"{p0}\"?'**
  String devOpsDisconnectFrom(String p0);

  /// No description provided for @devOpsAlsoRevokeThisDeviceApi.
  ///
  /// In en, this message translates to:
  /// **'Also revoke this device API key on TrueNAS'**
  String get devOpsAlsoRevokeThisDeviceApi;

  /// No description provided for @devOpsYouWillNeedToRe.
  ///
  /// In en, this message translates to:
  /// **'You will need to re-enter your password or API key next time.'**
  String get devOpsYouWillNeedToRe;

  /// No description provided for @devOpsDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get devOpsDisconnect;

  /// No description provided for @devOpsAuthenticateToShutDownTruenas.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to shut down TrueNAS'**
  String get devOpsAuthenticateToShutDownTruenas;

  /// No description provided for @devOpsAuthenticateToRebootTruenas.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to reboot TrueNAS'**
  String get devOpsAuthenticateToRebootTruenas;

  /// No description provided for @devOpsGracefulShutdownCommandSentTo.
  ///
  /// In en, this message translates to:
  /// **'Graceful shutdown command sent to {p0}.'**
  String devOpsGracefulShutdownCommandSentTo(String p0);

  /// No description provided for @devOpsGracefulRebootCommandSentTo.
  ///
  /// In en, this message translates to:
  /// **'Graceful reboot command sent to {p0}. Reconnect in 1–3 minutes.'**
  String devOpsGracefulRebootCommandSentTo(String p0);

  /// No description provided for @devOpsAuthenticateToManageSavedServers.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to manage saved servers and trusted certificates'**
  String get devOpsAuthenticateToManageSavedServers;

  /// No description provided for @devOpsSavedServersTrustedTlsCertificates.
  ///
  /// In en, this message translates to:
  /// **'Saved Servers & Trusted TLS Certificates (TOFU)'**
  String get devOpsSavedServersTrustedTlsCertificates;

  /// No description provided for @devOpsSavedServersTrustedCertificates.
  ///
  /// In en, this message translates to:
  /// **'Saved Servers & Trusted Certificates'**
  String get devOpsSavedServersTrustedCertificates;

  /// No description provided for @devOpsManageLocallySavedNasProfiles.
  ///
  /// In en, this message translates to:
  /// **'Manage locally saved NAS profiles and pinned SHA-256 certificate fingerprints'**
  String get devOpsManageLocallySavedNasProfiles;

  /// No description provided for @devOpsSavedNasServerProfiles.
  ///
  /// In en, this message translates to:
  /// **'Saved NAS Server Profiles ({p0})'**
  String devOpsSavedNasServerProfiles(String p0);

  /// No description provided for @devOpsNoSavedServerProfilesYet.
  ///
  /// In en, this message translates to:
  /// **'No saved server profiles yet.'**
  String get devOpsNoSavedServerProfilesYet;

  /// No description provided for @devOpsRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get devOpsRemote;

  /// No description provided for @devOpsEditServerProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit server profile'**
  String get devOpsEditServerProfile;

  /// No description provided for @devOpsDeleteProfileKeys.
  ///
  /// In en, this message translates to:
  /// **'Delete profile & keys'**
  String get devOpsDeleteProfileKeys;

  /// No description provided for @devOpsPinnedTlsCertificateFingerprintsTofu.
  ///
  /// In en, this message translates to:
  /// **'Pinned TLS Certificate Fingerprints (TOFU: {p0})'**
  String devOpsPinnedTlsCertificateFingerprintsTofu(String p0);

  /// No description provided for @devOpsTrustedServerCertificateFingerprints.
  ///
  /// In en, this message translates to:
  /// **'Trusted Server Certificate Fingerprints ({p0})'**
  String devOpsTrustedServerCertificateFingerprints(String p0);

  /// No description provided for @devOpsNoTrustedServerCertificateFingerprints.
  ///
  /// In en, this message translates to:
  /// **'No trusted server certificate fingerprints stored.'**
  String get devOpsNoTrustedServerCertificateFingerprints;

  /// No description provided for @devOpsCopyFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Copy fingerprint'**
  String get devOpsCopyFingerprint;

  /// No description provided for @devOpsForgetCertificatePin.
  ///
  /// In en, this message translates to:
  /// **'Forget certificate pin'**
  String get devOpsForgetCertificatePin;

  /// No description provided for @extStSyncedAppsCachedLocallyFor.
  ///
  /// In en, this message translates to:
  /// **'Synced \"{p0}\": {p1} apps cached locally for 0ms offline search.'**
  String extStSyncedAppsCachedLocallyFor(String p0, String p1);

  /// No description provided for @extStStoreZipExceedsTheMb.
  ///
  /// In en, this message translates to:
  /// **'Store ZIP exceeds the {p0} MB safety limit. Raw GitHub branch archives often bundle large screenshots — use the repository\'s lightweight Release .zip instead.'**
  String extStStoreZipExceedsTheMb(String p0);

  /// No description provided for @extStStoreDownloadReturnedHttp404.
  ///
  /// In en, this message translates to:
  /// **'Store download returned HTTP 404 (the upstream repository or branch may have moved, been renamed, or been taken offline). Please verify the URL or choose another store.'**
  String get extStStoreDownloadReturnedHttp404;

  /// No description provided for @extStPleaseEnterBothStoreName.
  ///
  /// In en, this message translates to:
  /// **'Please enter both store name and ZIP URL.'**
  String get extStPleaseEnterBothStoreName;

  /// No description provided for @extStManageExternalAppStores.
  ///
  /// In en, this message translates to:
  /// **'Manage External App Stores'**
  String get extStManageExternalAppStores;

  /// No description provided for @extStNoThirdPartyStoresAre.
  ///
  /// In en, this message translates to:
  /// **'No third-party stores are enabled by default. Subscribing downloads one ZIP index cached locally for offline browsing.'**
  String get extStNoThirdPartyStoresAre;

  /// No description provided for @extStOptionalMirrorPrefixAppliedTo.
  ///
  /// In en, this message translates to:
  /// **'Optional Mirror Prefix (applied to ZIP URL)'**
  String get extStOptionalMirrorPrefixAppliedTo;

  /// No description provided for @extStExampleHttpsGhProxyCom.
  ///
  /// In en, this message translates to:
  /// **'Example: https://gh-proxy.com/ (must start with https:// and end with /; prepended to GitHub ZIP URLs).'**
  String get extStExampleHttpsGhProxyCom;

  /// No description provided for @extStTipTheMirrorPrefixSpeeds.
  ///
  /// In en, this message translates to:
  /// **'Tip: The mirror prefix speeds up store ZIP downloads only. If Docker image pulls time out during install, configure a proxy or registry mirror on your TrueNAS host/router.'**
  String get extStTipTheMirrorPrefixSpeeds;

  /// No description provided for @extStCommunityPresetsOptIn.
  ///
  /// In en, this message translates to:
  /// **'Community Presets (Opt-In)'**
  String get extStCommunityPresetsOptIn;

  /// No description provided for @extStSubscribedCachedApps.
  ///
  /// In en, this message translates to:
  /// **'Subscribed · {p0} cached apps'**
  String extStSubscribedCachedApps(String p0);

  /// No description provided for @extStRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get extStRefresh;

  /// No description provided for @extStRemoveStore.
  ///
  /// In en, this message translates to:
  /// **'Remove store'**
  String get extStRemoveStore;

  /// No description provided for @extStAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get extStAdd;

  /// No description provided for @extStSubscribedCustomStores.
  ///
  /// In en, this message translates to:
  /// **'Subscribed Custom Stores'**
  String get extStSubscribedCustomStores;

  /// No description provided for @extStAddCustomXCasaosZip.
  ///
  /// In en, this message translates to:
  /// **'Add Custom x-casaos ZIP Store'**
  String get extStAddCustomXCasaosZip;

  /// No description provided for @extStStoreName.
  ///
  /// In en, this message translates to:
  /// **'Store Name'**
  String get extStStoreName;

  /// No description provided for @extStEGMyCommunityStore.
  ///
  /// In en, this message translates to:
  /// **'e.g. My Community Store'**
  String get extStEGMyCommunityStore;

  /// No description provided for @extStStoreZipUrlHttps.
  ///
  /// In en, this message translates to:
  /// **'Store ZIP URL (HTTPS)'**
  String get extStStoreZipUrlHttps;

  /// No description provided for @extStAddSync.
  ///
  /// In en, this message translates to:
  /// **'Add & Sync'**
  String get extStAddSync;

  /// No description provided for @extStDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get extStDone;

  /// No description provided for @onbQuickStartGuide.
  ///
  /// In en, this message translates to:
  /// **'Quick Start Guide'**
  String get onbQuickStartGuide;

  /// No description provided for @onbSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get onbSkip;

  /// No description provided for @onbIHaveTruenas.
  ///
  /// In en, this message translates to:
  /// **'I Have TrueNAS'**
  String get onbIHaveTruenas;

  /// No description provided for @onbTryDemoNas.
  ///
  /// In en, this message translates to:
  /// **'Try Demo NAS'**
  String get onbTryDemoNas;

  /// No description provided for @onbTryBuiltInDemoFirst.
  ///
  /// In en, this message translates to:
  /// **'Try Built-in Demo First'**
  String get onbTryBuiltInDemoFirst;

  /// No description provided for @onbStep1Question.
  ///
  /// In en, this message translates to:
  /// **'Where would you like to start?'**
  String get onbStep1Question;

  /// No description provided for @onbStep1Subtitle.
  ///
  /// In en, this message translates to:
  /// **'Answer 1–3 quick questions to tailor PoolDeck, or skip anytime.'**
  String get onbStep1Subtitle;

  /// No description provided for @onbHaveTruenasSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick read-only or full control, then scan your LAN'**
  String get onbHaveTruenasSubtitle;

  /// No description provided for @onbTryDemoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Explore the built-in TrueNAS sandbox — no server needed'**
  String get onbTryDemoSubtitle;

  /// No description provided for @onbNotInstalledTitle.
  ///
  /// In en, this message translates to:
  /// **'Haven\'t installed TrueNAS yet'**
  String get onbNotInstalledTitle;

  /// No description provided for @onbNotInstalledSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Video tutorials, official ISO downloads, and docs'**
  String get onbNotInstalledSubtitle;

  /// No description provided for @onbStep2Question.
  ///
  /// In en, this message translates to:
  /// **'How would you like to connect first?'**
  String get onbStep2Question;

  /// No description provided for @onbStep2Subtitle.
  ///
  /// In en, this message translates to:
  /// **'Switch between Read-Only and Full Control anytime after connecting.'**
  String get onbStep2Subtitle;

  /// No description provided for @onbAccessReadOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Inspection (Recommended)'**
  String get onbAccessReadOnlyTitle;

  /// No description provided for @onbAccessReadOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Inspect drives, pools, and apps safely with zero risk of changes. Uses session-only login by default; unlock or save credentials anytime.'**
  String get onbAccessReadOnlySubtitle;

  /// No description provided for @onbAccessAdminTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage Directly (Full Control)'**
  String get onbAccessAdminTitle;

  /// No description provided for @onbAccessAdminSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create pools, shared folders, snapshots, and apps right away'**
  String get onbAccessAdminSubtitle;

  /// No description provided for @onbStep3Question.
  ///
  /// In en, this message translates to:
  /// **'Which interface style fits you best?'**
  String get onbStep3Question;

  /// No description provided for @onbStep3Subtitle.
  ///
  /// In en, this message translates to:
  /// **'Switch freely between Simple and Pro modes anytime from the top bar or Settings.'**
  String get onbStep3Subtitle;

  /// No description provided for @onbModeSimpleTitle.
  ///
  /// In en, this message translates to:
  /// **'Simple Mode (Recommended)'**
  String get onbModeSimpleTitle;

  /// No description provided for @onbModeSimpleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Plain-language home NAS controls without ZFS jargon clutter'**
  String get onbModeSimpleSubtitle;

  /// No description provided for @onbModeProTitle.
  ///
  /// In en, this message translates to:
  /// **'Pro Admin Mode'**
  String get onbModeProTitle;

  /// No description provided for @onbModeProSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Surface full ZFS datasets, ZVOLs, VMs, networking, and diagnostics'**
  String get onbModeProSubtitle;

  /// No description provided for @onbStepProgress.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String onbStepProgress(String current, String total);

  /// No description provided for @onbReopenQuickStart.
  ///
  /// In en, this message translates to:
  /// **'Reopen Quick Start'**
  String get onbReopenQuickStart;

  /// No description provided for @onbInstallResourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Install & Tutorial Resources'**
  String get onbInstallResourcesTitle;

  /// No description provided for @onbInstallPrereqNote.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck connects to TrueNAS 25.10+ on any 64-bit PC or NAS (8 GB+ RAM, separate boot SSD & data drives). Follow an up-to-date video walkthrough or official docs below:'**
  String get onbInstallPrereqNote;

  /// No description provided for @onbTutorialSearchQuery.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Community Edition 25.10 install tutorial'**
  String get onbTutorialSearchQuery;

  /// No description provided for @onbSearchVideoTutorials.
  ///
  /// In en, this message translates to:
  /// **'Search YouTube Tutorials'**
  String get onbSearchVideoTutorials;

  /// No description provided for @onbSearchVideoTutorialsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'youtube.com — watch up-to-date setup walkthroughs'**
  String get onbSearchVideoTutorialsSubtitle;

  /// No description provided for @onbCopySearchQuery.
  ///
  /// In en, this message translates to:
  /// **'Copy search keyword'**
  String get onbCopySearchQuery;

  /// No description provided for @onbSearchQueryCopied.
  ///
  /// In en, this message translates to:
  /// **'Search keyword copied — paste it into any video or search app.'**
  String get onbSearchQueryCopied;

  /// No description provided for @onbOfficialDownloadTitle.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Download'**
  String get onbOfficialDownloadTitle;

  /// No description provided for @onbOfficialDownloadSubtitle.
  ///
  /// In en, this message translates to:
  /// **'www.truenas.com/download — free Community Edition ISO'**
  String get onbOfficialDownloadSubtitle;

  /// No description provided for @onbOfficialDocsTitle.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Documentation'**
  String get onbOfficialDocsTitle;

  /// No description provided for @onbOfficialDocsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'www.truenas.com/docs — hardware requirements & setup reference'**
  String get onbOfficialDocsSubtitle;

  /// No description provided for @onbLinkCopiedFallback.
  ///
  /// In en, this message translates to:
  /// **'Could not open browser automatically — link copied to clipboard.'**
  String get onbLinkCopiedFallback;

  /// No description provided for @onbManualCopyFallback.
  ///
  /// In en, this message translates to:
  /// **'Could not open browser or copy automatically — select and copy below:'**
  String get onbManualCopyFallback;

  /// No description provided for @settingsInstallResourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Install & Docs Resources'**
  String get settingsInstallResourcesTitle;

  /// No description provided for @settingsInstallResourcesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open official TrueNAS downloads, docs, and video tutorial search'**
  String get settingsInstallResourcesSubtitle;

  /// No description provided for @onbServerCredentialsSavedProtectWith.
  ///
  /// In en, this message translates to:
  /// **'Server credentials saved — protect with Biometric Lock?'**
  String get onbServerCredentialsSavedProtectWith;

  /// No description provided for @onbRequiresDeviceBiometricsWhenReturning.
  ///
  /// In en, this message translates to:
  /// **'Requires device biometrics when returning to the app or unlocking Full Admin. Toggle anytime in Settings.'**
  String get onbRequiresDeviceBiometricsWhenReturning;

  /// No description provided for @onbAuthenticateToEnablePooldeckBiometric.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to enable PoolDeck Biometric Lock'**
  String get onbAuthenticateToEnablePooldeckBiometric;

  /// No description provided for @onbBiometricLockEnabled.
  ///
  /// In en, this message translates to:
  /// **'Biometric Lock enabled.'**
  String get onbBiometricLockEnabled;

  /// No description provided for @onbEnableNow.
  ///
  /// In en, this message translates to:
  /// **'Enable Now'**
  String get onbEnableNow;

  /// No description provided for @onbNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not Now'**
  String get onbNotNow;

  /// No description provided for @actPoolScrubCheck.
  ///
  /// In en, this message translates to:
  /// **'Pool Scrub Check'**
  String get actPoolScrubCheck;

  /// No description provided for @actCreateStoragePool.
  ///
  /// In en, this message translates to:
  /// **'Create Storage Pool'**
  String get actCreateStoragePool;

  /// No description provided for @actReplaceFaultyDrive.
  ///
  /// In en, this message translates to:
  /// **'Replace Faulty Drive'**
  String get actReplaceFaultyDrive;

  /// No description provided for @actImportExistingPool.
  ///
  /// In en, this message translates to:
  /// **'Import Existing Pool'**
  String get actImportExistingPool;

  /// No description provided for @actWipeUnusedDrive.
  ///
  /// In en, this message translates to:
  /// **'Wipe Unused Drive'**
  String get actWipeUnusedDrive;

  /// No description provided for @actInstallApp.
  ///
  /// In en, this message translates to:
  /// **'Install App'**
  String get actInstallApp;

  /// No description provided for @actUpgradeApp.
  ///
  /// In en, this message translates to:
  /// **'Upgrade App'**
  String get actUpgradeApp;

  /// No description provided for @actStartApp.
  ///
  /// In en, this message translates to:
  /// **'Start App'**
  String get actStartApp;

  /// No description provided for @actStopApp.
  ///
  /// In en, this message translates to:
  /// **'Stop App'**
  String get actStopApp;

  /// No description provided for @actDeleteApp.
  ///
  /// In en, this message translates to:
  /// **'Delete App'**
  String get actDeleteApp;

  /// No description provided for @actSyncOfficialCatalog.
  ///
  /// In en, this message translates to:
  /// **'Sync Official Catalog'**
  String get actSyncOfficialCatalog;

  /// No description provided for @actCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync Task'**
  String get actCloudSyncTask;

  /// No description provided for @actZfsReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'ZFS Replication Task'**
  String get actZfsReplicationTask;

  /// No description provided for @actTruenasSystemUpdate.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS System Update'**
  String get actTruenasSystemUpdate;

  /// No description provided for @actExportConfigBackup.
  ///
  /// In en, this message translates to:
  /// **'Export Config Backup'**
  String get actExportConfigBackup;

  /// No description provided for @actRestoreConfigBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore Config Backup'**
  String get actRestoreConfigBackup;

  /// No description provided for @actStartVirtualMachine.
  ///
  /// In en, this message translates to:
  /// **'Start Virtual Machine'**
  String get actStartVirtualMachine;

  /// No description provided for @actStopVirtualMachine.
  ///
  /// In en, this message translates to:
  /// **'Stop Virtual Machine'**
  String get actStopVirtualMachine;

  /// No description provided for @actBulkBackgroundOperation.
  ///
  /// In en, this message translates to:
  /// **'Bulk Background Operation'**
  String get actBulkBackgroundOperation;

  /// No description provided for @actSystemJob.
  ///
  /// In en, this message translates to:
  /// **'System Job'**
  String get actSystemJob;

  /// No description provided for @actAbortJob.
  ///
  /// In en, this message translates to:
  /// **'Abort Job #{p0}?'**
  String actAbortJob(String p0);

  /// No description provided for @actSendAbortSignalToTruenas.
  ///
  /// In en, this message translates to:
  /// **'Send abort signal to TrueNAS for \"{p0}\". In-flight operations may stop partway.'**
  String actSendAbortSignalToTruenas(String p0);

  /// No description provided for @actJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get actJustNow;

  /// No description provided for @actMAgo.
  ///
  /// In en, this message translates to:
  /// **'{p0}m ago'**
  String actMAgo(String p0);

  /// No description provided for @actHAgo.
  ///
  /// In en, this message translates to:
  /// **'{p0}h ago'**
  String actHAgo(String p0);

  /// No description provided for @actDAgo.
  ///
  /// In en, this message translates to:
  /// **'{p0}d ago'**
  String actDAgo(String p0);

  /// No description provided for @actActivityCenter.
  ///
  /// In en, this message translates to:
  /// **'Activity Center'**
  String get actActivityCenter;

  /// No description provided for @actLiveTruenasSystemAlertsWith.
  ///
  /// In en, this message translates to:
  /// **'Live TrueNAS system alerts with deep links to affected resources'**
  String get actLiveTruenasSystemAlertsWith;

  /// No description provided for @actLiveProgressForScrubBackup.
  ///
  /// In en, this message translates to:
  /// **'Live progress for Scrub, Backup, App Deployments & OS Updates'**
  String get actLiveProgressForScrubBackup;

  /// No description provided for @actDismissAll.
  ///
  /// In en, this message translates to:
  /// **'Dismiss All'**
  String get actDismissAll;

  /// No description provided for @actRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get actRefresh;

  /// No description provided for @actAlerts.
  ///
  /// In en, this message translates to:
  /// **'Alerts ({p0})'**
  String actAlerts(String p0);

  /// No description provided for @actJobsActive.
  ///
  /// In en, this message translates to:
  /// **'Jobs ({p0} active)'**
  String actJobsActive(String p0);

  /// No description provided for @actJobs.
  ///
  /// In en, this message translates to:
  /// **'Jobs'**
  String get actJobs;

  /// No description provided for @actCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical ({p0})'**
  String actCritical(String p0);

  /// No description provided for @actNotice.
  ///
  /// In en, this message translates to:
  /// **'Notice ({p0})'**
  String actNotice(String p0);

  /// No description provided for @actNoActiveAlertsToReview.
  ///
  /// In en, this message translates to:
  /// **'No active alerts to review.'**
  String get actNoActiveAlertsToReview;

  /// No description provided for @actFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed ({p0})'**
  String actFailed(String p0);

  /// No description provided for @actNoMatchingTruenasBackgroundJobs.
  ///
  /// In en, this message translates to:
  /// **'No matching TrueNAS background jobs.'**
  String get actNoMatchingTruenasBackgroundJobs;

  /// No description provided for @actAbort.
  ///
  /// In en, this message translates to:
  /// **'Abort'**
  String get actAbort;

  /// No description provided for @actHideJson.
  ///
  /// In en, this message translates to:
  /// **'Hide JSON'**
  String get actHideJson;

  /// No description provided for @actInspectJobJson.
  ///
  /// In en, this message translates to:
  /// **'Inspect Job JSON'**
  String get actInspectJobJson;

  /// No description provided for @alrtActivityCenterAlertsJobs.
  ///
  /// In en, this message translates to:
  /// **'Activity Center (Alerts & Jobs)'**
  String get alrtActivityCenterAlertsJobs;

  /// No description provided for @alrtBackgroundJobsQueue.
  ///
  /// In en, this message translates to:
  /// **'Background Jobs Queue'**
  String get alrtBackgroundJobsQueue;

  /// No description provided for @alrtSystemAlerts.
  ///
  /// In en, this message translates to:
  /// **'System Alerts'**
  String get alrtSystemAlerts;

  /// No description provided for @bnrNetworkChangesPermanentlySaved.
  ///
  /// In en, this message translates to:
  /// **'Network changes permanently saved'**
  String get bnrNetworkChangesPermanentlySaved;

  /// No description provided for @bnrCheckInFailed.
  ///
  /// In en, this message translates to:
  /// **'Check-in failed: {p0}'**
  String bnrCheckInFailed(String p0);

  /// No description provided for @bnrRolledBackToPreviousNetwork.
  ///
  /// In en, this message translates to:
  /// **'Rolled back to previous network config'**
  String get bnrRolledBackToPreviousNetwork;

  /// No description provided for @bnrRollbackFailed.
  ///
  /// In en, this message translates to:
  /// **'Rollback failed: {p0}'**
  String bnrRollbackFailed(String p0);

  /// No description provided for @bnrNetworkAntiLockoutTestS.
  ///
  /// In en, this message translates to:
  /// **'Network Anti-Lockout Test · {p0}s until auto-rollback'**
  String bnrNetworkAntiLockoutTestS(String p0);

  /// No description provided for @bnrRollback.
  ///
  /// In en, this message translates to:
  /// **'Rollback'**
  String get bnrRollback;

  /// No description provided for @bnrKeepChanges.
  ///
  /// In en, this message translates to:
  /// **'Keep Changes'**
  String get bnrKeepChanges;

  /// No description provided for @appEdInvalidComposeYaml.
  ///
  /// In en, this message translates to:
  /// **'Invalid Compose YAML.'**
  String get appEdInvalidComposeYaml;

  /// No description provided for @appEdHighRiskFindingsDetectedAcknowledge.
  ///
  /// In en, this message translates to:
  /// **'High-risk findings detected — acknowledge the safety box below first.'**
  String get appEdHighRiskFindingsDetectedAcknowledge;

  /// No description provided for @appEdEditCompose.
  ///
  /// In en, this message translates to:
  /// **'Edit Compose: {p0}'**
  String appEdEditCompose(String p0);

  /// No description provided for @appEdAppConfiguration.
  ///
  /// In en, this message translates to:
  /// **'App Configuration: {p0}'**
  String appEdAppConfiguration(String p0);

  /// No description provided for @appEdLoadedViaOfficialAppConfig.
  ///
  /// In en, this message translates to:
  /// **'Loaded via official app.config · Linted & previewed before app.update'**
  String get appEdLoadedViaOfficialAppConfig;

  /// No description provided for @appEdLiveOfficialCatalogConfigurationSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Live official catalog configuration snapshot (secrets masked)'**
  String get appEdLiveOfficialCatalogConfigurationSnapshot;

  /// No description provided for @appEdEditFullFormInTruenas.
  ///
  /// In en, this message translates to:
  /// **'Edit Full Form in TrueNAS'**
  String get appEdEditFullFormInTruenas;

  /// No description provided for @appEdReadOnlyView.
  ///
  /// In en, this message translates to:
  /// **'Read-Only (View)'**
  String get appEdReadOnlyView;

  /// No description provided for @appEdPreviewUpdate.
  ///
  /// In en, this message translates to:
  /// **'Preview & Update'**
  String get appEdPreviewUpdate;

  /// No description provided for @appEdLoadingLiveConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Loading live configuration…'**
  String get appEdLoadingLiveConfiguration;

  /// No description provided for @appEdReLint.
  ///
  /// In en, this message translates to:
  /// **'Re-Lint'**
  String get appEdReLint;

  /// No description provided for @appEdCopiedComposeYaml.
  ///
  /// In en, this message translates to:
  /// **'Copied Compose YAML'**
  String get appEdCopiedComposeYaml;

  /// No description provided for @appEdDetectedDockerComposeIncludeExternal.
  ///
  /// In en, this message translates to:
  /// **'Detected Docker Compose include ({p0} external file(s)): PoolDeck preserves include directives verbatim; services inside external files are not linted inline.'**
  String appEdDetectedDockerComposeIncludeExternal(String p0);

  /// No description provided for @appEdSecurityLinterFindingSIncl.
  ///
  /// In en, this message translates to:
  /// **'Security Linter: {p0} finding(s) incl. High Risk'**
  String appEdSecurityLinterFindingSIncl(String p0);

  /// No description provided for @appEdSecurityLinterAdvisories.
  ///
  /// In en, this message translates to:
  /// **'Security Linter Advisories ({p0})'**
  String appEdSecurityLinterAdvisories(String p0);

  /// No description provided for @appEdIUnderstandTheHighRisk.
  ///
  /// In en, this message translates to:
  /// **'I understand the high-risk findings above and confirm updating'**
  String get appEdIUnderstandTheHighRisk;

  /// No description provided for @appEdOfficialCatalogAppsUseTruenas.
  ///
  /// In en, this message translates to:
  /// **'Official catalog apps use TrueNAS dynamic form schemas. Live settings are shown below with secrets masked. Use the button below to edit the full native form, or convert to Custom Compose for inline YAML editing.'**
  String get appEdOfficialCatalogAppsUseTruenas;

  /// No description provided for @appEdNoConfigurationEntriesReturned.
  ///
  /// In en, this message translates to:
  /// **'No configuration entries returned.'**
  String get appEdNoConfigurationEntriesReturned;

  /// No description provided for @appEdNestedKeys.
  ///
  /// In en, this message translates to:
  /// **'{p0} nested keys'**
  String appEdNestedKeys(String p0);

  /// No description provided for @appEdItems.
  ///
  /// In en, this message translates to:
  /// **'{p0} items'**
  String appEdItems(String p0);

  /// No description provided for @appEdCopiedMaskedConfigJson.
  ///
  /// In en, this message translates to:
  /// **'Copied masked config JSON'**
  String get appEdCopiedMaskedConfigJson;

  /// No description provided for @appEdCopyMaskedJson.
  ///
  /// In en, this message translates to:
  /// **'Copy Masked JSON'**
  String get appEdCopyMaskedJson;

  /// No description provided for @uiJsonPayloadPreview.
  ///
  /// In en, this message translates to:
  /// **'JSON Payload Preview'**
  String get uiJsonPayloadPreview;

  /// No description provided for @uiLines.
  ///
  /// In en, this message translates to:
  /// **'{p0} lines'**
  String uiLines(String p0);

  /// No description provided for @uiExpandFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Expand fullscreen'**
  String get uiExpandFullscreen;

  /// No description provided for @uiCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get uiCopied;

  /// No description provided for @uiCopyFormattedJson.
  ///
  /// In en, this message translates to:
  /// **'Copy formatted JSON'**
  String get uiCopyFormattedJson;

  /// No description provided for @catInInstalledViaTheOfficialTruenas.
  ///
  /// In en, this message translates to:
  /// **'Installed via the official TrueNAS Catalog with native upgrade and rollback support.'**
  String get catInInstalledViaTheOfficialTruenas;

  /// No description provided for @catInInstallOfficialApp.
  ///
  /// In en, this message translates to:
  /// **'Install Official App: {p0}'**
  String catInInstallOfficialApp(String p0);

  /// No description provided for @catInCouldNotLoadOfficialTruenas.
  ///
  /// In en, this message translates to:
  /// **'Could not load official TrueNAS Catalog schema (catalog may not be synced yet or NAS is offline).'**
  String get catInCouldNotLoadOfficialTruenas;

  /// No description provided for @catInRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get catInRetry;

  /// No description provided for @catInUseOfflineComposeFallback.
  ///
  /// In en, this message translates to:
  /// **'Use Offline Compose Fallback'**
  String get catInUseOfflineComposeFallback;

  /// No description provided for @catInThisOfficialAppRequiresAdvanced.
  ///
  /// In en, this message translates to:
  /// **'This official app requires advanced conditional fields. Complete installation in TrueNAS Native WebUI:'**
  String get catInThisOfficialAppRequiresAdvanced;

  /// No description provided for @catInOpenNativeTruenasInstallPage.
  ///
  /// In en, this message translates to:
  /// **'Open Native TrueNAS Install Page'**
  String get catInOpenNativeTruenasInstallPage;

  /// No description provided for @catInGenerateStrongSecret.
  ///
  /// In en, this message translates to:
  /// **'Generate strong secret'**
  String get catInGenerateStrongSecret;

  /// No description provided for @catInAdditionalStorageMountsMediaData.
  ///
  /// In en, this message translates to:
  /// **'Additional Storage Mounts (Media / Data)'**
  String get catInAdditionalStorageMountsMediaData;

  /// No description provided for @catInAddMount.
  ///
  /// In en, this message translates to:
  /// **'Add Mount'**
  String get catInAddMount;

  /// No description provided for @catInClickAddMountToAttach.
  ///
  /// In en, this message translates to:
  /// **'Click \"Add Mount\" to attach Shared Spaces or /mnt/ folders into the container (e.g. /media).'**
  String get catInClickAddMountToAttach;

  /// No description provided for @catInContainerMountPath.
  ///
  /// In en, this message translates to:
  /// **'Container Mount Path'**
  String get catInContainerMountPath;

  /// No description provided for @catInRemoveMount.
  ///
  /// In en, this message translates to:
  /// **'Remove mount'**
  String get catInRemoveMount;

  /// No description provided for @catInHostSpaceDatasetPath.
  ///
  /// In en, this message translates to:
  /// **'Host Space / Dataset Path'**
  String get catInHostSpaceDatasetPath;

  /// No description provided for @catInDoNotMount.
  ///
  /// In en, this message translates to:
  /// **'Do not mount'**
  String get catInDoNotMount;

  /// No description provided for @catInReadOnlyMountKeepsExisting.
  ///
  /// In en, this message translates to:
  /// **'Read-only mount (keeps existing ACLs unchanged; ideal for media libraries)'**
  String get catInReadOnlyMountKeepsExisting;

  /// No description provided for @catInStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage: {p0}'**
  String catInStorage(String p0);

  /// No description provided for @catInSharedSpace.
  ///
  /// In en, this message translates to:
  /// **'Shared Space ({p0})'**
  String catInSharedSpace(String p0);

  /// No description provided for @catInWritableSpacesReceiveMergePreserving.
  ///
  /// In en, this message translates to:
  /// **'Writable spaces receive merge-preserving apps (UID 568) access; protected ACL datasets stay locked'**
  String get catInWritableSpacesReceiveMergePreserving;

  /// No description provided for @catInPickASharedSpaceFor.
  ///
  /// In en, this message translates to:
  /// **'Pick a shared space for app data; protected folders stay locked'**
  String get catInPickASharedSpaceFor;

  /// No description provided for @catInTruenasManagedVolumeIxvolume.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Managed Volume (ixVolume)'**
  String get catInTruenasManagedVolumeIxvolume;

  /// No description provided for @catInAutomaticSystemStorageRecommended.
  ///
  /// In en, this message translates to:
  /// **'Automatic System Storage (Recommended)'**
  String get catInAutomaticSystemStorageRecommended;

  /// No description provided for @catInPassthroughIgpuGpuHardwareTranscoding.
  ///
  /// In en, this message translates to:
  /// **'Passthrough iGPU / GPU Hardware Transcoding'**
  String get catInPassthroughIgpuGpuHardwareTranscoding;

  /// No description provided for @catInEnableHardwareAccelerationRecommended.
  ///
  /// In en, this message translates to:
  /// **'Enable Hardware Acceleration (Recommended)'**
  String get catInEnableHardwareAccelerationRecommended;

  /// No description provided for @catInWebuiPort.
  ///
  /// In en, this message translates to:
  /// **'WebUI Port'**
  String get catInWebuiPort;

  /// No description provided for @catInDefaultPortIsInUse.
  ///
  /// In en, this message translates to:
  /// **'Default port {p0} is in use; auto-selected {p1}'**
  String catInDefaultPortIsInUse(String p0, String p1);

  /// No description provided for @catInTimezoneTz.
  ///
  /// In en, this message translates to:
  /// **'Timezone (TZ)'**
  String get catInTimezoneTz;

  /// No description provided for @catInAdvancedParameters.
  ///
  /// In en, this message translates to:
  /// **'Advanced Parameters'**
  String get catInAdvancedParameters;

  /// No description provided for @catInExtraMountsTimezoneOptionalSettings.
  ///
  /// In en, this message translates to:
  /// **'Extra mounts, timezone & optional settings (pre-filled)'**
  String get catInExtraMountsTimezoneOptionalSettings;

  /// No description provided for @psWizMirrorRedundancy.
  ///
  /// In en, this message translates to:
  /// **'Mirror Redundancy'**
  String get psWizMirrorRedundancy;

  /// No description provided for @psWiz1DriveTolerance.
  ///
  /// In en, this message translates to:
  /// **'1-Drive Tolerance'**
  String get psWiz1DriveTolerance;

  /// No description provided for @psWiz2DriveTolerance.
  ///
  /// In en, this message translates to:
  /// **'2-Drive Tolerance'**
  String get psWiz2DriveTolerance;

  /// No description provided for @psWizNoRedundancy.
  ///
  /// In en, this message translates to:
  /// **'No Redundancy'**
  String get psWizNoRedundancy;

  /// No description provided for @psWizSwitchToOptimalZeroWaste.
  ///
  /// In en, this message translates to:
  /// **'Switch to Optimal Zero-Waste Layout ({p0} matched drives • {p1} • {p2} usable)'**
  String psWizSwitchToOptimalZeroWaste(String p0, String p1, String p2);

  /// No description provided for @psWizAllSsdNvmePoolDetected.
  ///
  /// In en, this message translates to:
  /// **'All-SSD/NVMe pool detected: enable ZFS Auto-TRIM after creation (Recommended)'**
  String get psWizAllSsdNvmePoolDetected;

  /// No description provided for @psWizCreatingAPoolErasesExisting.
  ///
  /// In en, this message translates to:
  /// **'Creating a pool erases existing data on the selected drives. You will confirm this in the next preview step.'**
  String get psWizCreatingAPoolErasesExisting;

  /// No description provided for @psWizWayMirrorCopies1Drive.
  ///
  /// In en, this message translates to:
  /// **'{p0}-Way Mirror ({p0} copies, 1-drive usable)'**
  String psWizWayMirrorCopies1Drive(String p0);

  /// No description provided for @psWizAllDrivesStoreIdenticalCopies.
  ///
  /// In en, this message translates to:
  /// **'All {p0} drives store identical copies (survives {p1} failures), giving 1-drive usable capacity (not striped RAID10).'**
  String psWizAllDrivesStoreIdenticalCopies(String p0, String p1);

  /// No description provided for @psWizFree.
  ///
  /// In en, this message translates to:
  /// **'{p0} ({p1} free)'**
  String psWizFree(String p0, String p1);

  /// No description provided for @psWizUseLettersNumbersHyphensOr.
  ///
  /// In en, this message translates to:
  /// **'Use letters, numbers, hyphens (-), or underscores (_); add plain notes below'**
  String get psWizUseLettersNumbersHyphensOr;

  /// No description provided for @psWizTipTruenasDisablesSmbLogin.
  ///
  /// In en, this message translates to:
  /// **'Tip: TrueNAS disables SMB login for truenas_admin by default. Create your first family SMB account (e.g. alex) so Windows, Mac & phones can sign in.'**
  String get psWizTipTruenasDisablesSmbLogin;

  /// No description provided for @psWizUse232LowercaseAscii.
  ///
  /// In en, this message translates to:
  /// **'Use 2-32 lowercase ASCII letters/digits'**
  String get psWizUse232LowercaseAscii;

  /// No description provided for @psWizPasswordMustBeAtLeast.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 4 chars'**
  String get psWizPasswordMustBeAtLeast;

  /// No description provided for @psWizCreateGrantReadWrite.
  ///
  /// In en, this message translates to:
  /// **'Create & Grant Read/Write'**
  String get psWizCreateGrantReadWrite;

  /// No description provided for @psWizUseLowercaseAsciiLettersDigits.
  ///
  /// In en, this message translates to:
  /// **'Use lowercase ASCII letters, digits, _ or - only (e.g. alex), starting with a letter.'**
  String get psWizUseLowercaseAsciiLettersDigits;

  /// No description provided for @psWizPleaseEnterAValidLogin.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid login username.'**
  String get psWizPleaseEnterAValidLogin;

  /// No description provided for @psWizPleaseEnterTheMemberDisplay.
  ///
  /// In en, this message translates to:
  /// **'Please enter the member display name.'**
  String get psWizPleaseEnterTheMemberDisplay;

  /// No description provided for @psWizPasswordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get psWizPasswordsDoNotMatch;

  /// No description provided for @psWizCreateFamilyMember.
  ///
  /// In en, this message translates to:
  /// **'Create Family Member: {p0}'**
  String psWizCreateFamilyMember(String p0);

  /// No description provided for @psWizCreatesALocalSmbEnabled.
  ///
  /// In en, this message translates to:
  /// **'Creates a local SMB-enabled TrueNAS user ({p0}) for shared folders without system admin privileges. Password is redacted.'**
  String psWizCreatesALocalSmbEnabled(String p0);

  /// No description provided for @psWizCreateLocalSmbUser.
  ///
  /// In en, this message translates to:
  /// **'Create local SMB user {p0} ({p1})'**
  String psWizCreateLocalSmbUser(String p0, String p1);

  /// No description provided for @psWizEGAlexLowercaseAscii.
  ///
  /// In en, this message translates to:
  /// **'e.g. alex (lowercase ASCII)'**
  String get psWizEGAlexLowercaseAscii;

  /// No description provided for @psWizEGAlexChen.
  ///
  /// In en, this message translates to:
  /// **'e.g. Alex Chen'**
  String get psWizEGAlexChen;

  /// No description provided for @psWizConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get psWizConfirmPassword;

  /// No description provided for @bayFree.
  ///
  /// In en, this message translates to:
  /// **'{p0} free'**
  String bayFree(String p0);

  /// No description provided for @bayResilvering.
  ///
  /// In en, this message translates to:
  /// **'Resilvering • {p0}%'**
  String bayResilvering(String p0);

  /// No description provided for @bayDriveCrit.
  ///
  /// In en, this message translates to:
  /// **'{p0} Drive Crit'**
  String bayDriveCrit(String p0);

  /// No description provided for @bayDriveWarn.
  ///
  /// In en, this message translates to:
  /// **'{p0} Drive Warn'**
  String bayDriveWarn(String p0);

  /// No description provided for @bayDrives.
  ///
  /// In en, this message translates to:
  /// **'{p0} drives'**
  String bayDrives(String p0);

  /// No description provided for @bayCritical.
  ///
  /// In en, this message translates to:
  /// **'{p0} critical'**
  String bayCritical(String p0);

  /// No description provided for @bayWarn.
  ///
  /// In en, this message translates to:
  /// **'{p0} warn'**
  String bayWarn(String p0);

  /// No description provided for @bay0Errors.
  ///
  /// In en, this message translates to:
  /// **'0 errors'**
  String get bay0Errors;

  /// No description provided for @bayPeakC.
  ///
  /// In en, this message translates to:
  /// **'Peak {p0}°C'**
  String bayPeakC(String p0);

  /// No description provided for @bayD.
  ///
  /// In en, this message translates to:
  /// **'{p0}d'**
  String bayD(String p0);

  /// No description provided for @bayScrubNow.
  ///
  /// In en, this message translates to:
  /// **'Scrub Now'**
  String get bayScrubNow;

  /// No description provided for @bayCheckHealth.
  ///
  /// In en, this message translates to:
  /// **'Check Health'**
  String get bayCheckHealth;

  /// No description provided for @bayProtectedByReadOnlyGuardrail.
  ///
  /// In en, this message translates to:
  /// **'Protected by read-only guardrail; inspect schedule here or manage in TrueNAS WebUI'**
  String get bayProtectedByReadOnlyGuardrail;

  /// No description provided for @bayScrubTrim.
  ///
  /// In en, this message translates to:
  /// **'Scrub & TRIM'**
  String get bayScrubTrim;

  /// No description provided for @bayMaintenance.
  ///
  /// In en, this message translates to:
  /// **'Maintenance'**
  String get bayMaintenance;

  /// No description provided for @bayDataVdevsData.
  ///
  /// In en, this message translates to:
  /// **'Data VDEVs (DATA)'**
  String get bayDataVdevsData;

  /// No description provided for @bayDataDrives.
  ///
  /// In en, this message translates to:
  /// **'Data Drives'**
  String get bayDataDrives;

  /// No description provided for @bayMetadataVdevSpecial.
  ///
  /// In en, this message translates to:
  /// **'Metadata VDEV (SPECIAL)'**
  String get bayMetadataVdevSpecial;

  /// No description provided for @bayMetadataDrives.
  ///
  /// In en, this message translates to:
  /// **'Metadata Drives'**
  String get bayMetadataDrives;

  /// No description provided for @bayDedupVdevDedup.
  ///
  /// In en, this message translates to:
  /// **'Dedup VDEV (DEDUP)'**
  String get bayDedupVdevDedup;

  /// No description provided for @bayReadCacheL2arc.
  ///
  /// In en, this message translates to:
  /// **'Read Cache (L2ARC)'**
  String get bayReadCacheL2arc;

  /// No description provided for @bayWriteLogSlog.
  ///
  /// In en, this message translates to:
  /// **'Write Log (SLOG)'**
  String get bayWriteLogSlog;

  /// No description provided for @bayHotSparesSpare.
  ///
  /// In en, this message translates to:
  /// **'Hot Spares (SPARE)'**
  String get bayHotSparesSpare;

  /// No description provided for @bayDriveBays.
  ///
  /// In en, this message translates to:
  /// **'Drive Bays ({p0})'**
  String bayDriveBays(String p0);

  /// No description provided for @bayBays.
  ///
  /// In en, this message translates to:
  /// **'Bays'**
  String get bayBays;

  /// No description provided for @bayIssues.
  ///
  /// In en, this message translates to:
  /// **'Issues'**
  String get bayIssues;

  /// No description provided for @bayTemp.
  ///
  /// In en, this message translates to:
  /// **'Temp'**
  String get bayTemp;

  /// No description provided for @bayNvmeNoSensor.
  ///
  /// In en, this message translates to:
  /// **'NVMe · No sensor'**
  String get bayNvmeNoSensor;

  /// No description provided for @bayNoSensor.
  ///
  /// In en, this message translates to:
  /// **'No sensor'**
  String get bayNoSensor;

  /// No description provided for @bayExportedZfsPoolDrive.
  ///
  /// In en, this message translates to:
  /// **'Exported ZFS Pool Drive'**
  String get bayExportedZfsPoolDrive;

  /// No description provided for @bayUnusedStandbyDrive.
  ///
  /// In en, this message translates to:
  /// **'Unused Standby Drive'**
  String get bayUnusedStandbyDrive;

  /// No description provided for @bayExportedPool.
  ///
  /// In en, this message translates to:
  /// **'Exported pool ({p0})'**
  String bayExportedPool(String p0);

  /// No description provided for @bayUnassigned.
  ///
  /// In en, this message translates to:
  /// **'UNASSIGNED'**
  String get bayUnassigned;

  /// No description provided for @bayAlwaysOnNoSpindown.
  ///
  /// In en, this message translates to:
  /// **'Always On (No spindown)'**
  String get bayAlwaysOnNoSpindown;

  /// No description provided for @bayStandbyAfterMin.
  ///
  /// In en, this message translates to:
  /// **'Standby after {p0} min'**
  String bayStandbyAfterMin(String p0);

  /// No description provided for @bayDisabledMaxPerformance.
  ///
  /// In en, this message translates to:
  /// **'Disabled (Max performance)'**
  String get bayDisabledMaxPerformance;

  /// No description provided for @baySolidStateNoSpindle.
  ///
  /// In en, this message translates to:
  /// **'Solid-State (No spindle)'**
  String get baySolidStateNoSpindle;

  /// No description provided for @bayDriveHardwareDetails.
  ///
  /// In en, this message translates to:
  /// **'Drive Hardware Details: {p0}'**
  String bayDriveHardwareDetails(String p0);

  /// No description provided for @bayVdevRole.
  ///
  /// In en, this message translates to:
  /// **'Vdev Role'**
  String get bayVdevRole;

  /// No description provided for @bayZfsStatus.
  ///
  /// In en, this message translates to:
  /// **'ZFS Status'**
  String get bayZfsStatus;

  /// No description provided for @bayModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get bayModel;

  /// No description provided for @bayFullSerial.
  ///
  /// In en, this message translates to:
  /// **'Full Serial'**
  String get bayFullSerial;

  /// No description provided for @bayMediaBus.
  ///
  /// In en, this message translates to:
  /// **'Media / Bus'**
  String get bayMediaBus;

  /// No description provided for @baySpindleRpm.
  ///
  /// In en, this message translates to:
  /// **'Spindle RPM'**
  String get baySpindleRpm;

  /// No description provided for @bayCapacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get bayCapacity;

  /// No description provided for @bayTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get bayTemperature;

  /// No description provided for @bayCWarnCCritC.
  ///
  /// In en, this message translates to:
  /// **'{p0}°C (Warn ≥{p1}°C · Crit ≥{p2}°C)'**
  String bayCWarnCCritC(String p0, String p1, String p2);

  /// No description provided for @bayNA.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get bayNA;

  /// No description provided for @bayZfsIOErrors.
  ///
  /// In en, this message translates to:
  /// **'ZFS I/O Errors'**
  String get bayZfsIOErrors;

  /// No description provided for @bayPowerBusPolicy.
  ///
  /// In en, this message translates to:
  /// **'Power & Bus Policy'**
  String get bayPowerBusPolicy;

  /// No description provided for @bayTransferMode.
  ///
  /// In en, this message translates to:
  /// **'Transfer Mode'**
  String get bayTransferMode;

  /// No description provided for @bayHddStandby.
  ///
  /// In en, this message translates to:
  /// **'HDD Standby'**
  String get bayHddStandby;

  /// No description provided for @bayAdvPowerMgmt.
  ///
  /// In en, this message translates to:
  /// **'Adv. Power Mgmt'**
  String get bayAdvPowerMgmt;

  /// No description provided for @bay24HourThermalTelemetry.
  ///
  /// In en, this message translates to:
  /// **'24-Hour Thermal Telemetry'**
  String get bay24HourThermalTelemetry;

  /// No description provided for @bay24hMin.
  ///
  /// In en, this message translates to:
  /// **'24h Min'**
  String get bay24hMin;

  /// No description provided for @bay24hAvg.
  ///
  /// In en, this message translates to:
  /// **'24h Avg'**
  String get bay24hAvg;

  /// No description provided for @bay24hPeak.
  ///
  /// In en, this message translates to:
  /// **'24h Peak'**
  String get bay24hPeak;

  /// No description provided for @bayFetching24hTemperatureHistory.
  ///
  /// In en, this message translates to:
  /// **'Fetching 24h temperature history…'**
  String get bayFetching24hTemperatureHistory;

  /// No description provided for @bayNo24hTemperatureAggregateRecorded.
  ///
  /// In en, this message translates to:
  /// **'No 24h temperature aggregate recorded yet (virtual/USB drives or recently booted hosts may lack samples).'**
  String get bayNo24hTemperatureAggregateRecorded;

  /// No description provided for @bayNativeDiskHealth.
  ///
  /// In en, this message translates to:
  /// **'Native Disk Health · {p0}'**
  String bayNativeDiskHealth(String p0);

  /// No description provided for @bayAggregatedFromOfficialTruenasTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Aggregated from official TrueNAS telemetry (ZFS I/O errors, 24h thermals & system SMART alerts). For power-on hours, raw 05/C5/C6 attributes, or NVMe wear charts, pair with Scheduled SMART Self-Tests or deploy Scrutiny from the App Center.'**
  String get bayAggregatedFromOfficialTruenasTelemetry;

  /// No description provided for @bayAdvancedMaintenance.
  ///
  /// In en, this message translates to:
  /// **'Advanced Maintenance'**
  String get bayAdvancedMaintenance;

  /// No description provided for @bayOnlyNeededWhenRepurposingDrives.
  ///
  /// In en, this message translates to:
  /// **'Only needed when repurposing drives with leftover partitions'**
  String get bayOnlyNeededWhenRepurposingDrives;

  /// No description provided for @bayQuickWipeClearsPartitionTables.
  ///
  /// In en, this message translates to:
  /// **'Quick Wipe clears partition tables and leftover pool labels on this unused drive so it can join a new pool. Requires confirmation before running.'**
  String get bayQuickWipeClearsPartitionTables;

  /// No description provided for @bayQuickWipeUnusedDrive.
  ///
  /// In en, this message translates to:
  /// **'Quick Wipe Unused Drive'**
  String get bayQuickWipeUnusedDrive;

  /// No description provided for @bayOldZfsPoolWipeFirst.
  ///
  /// In en, this message translates to:
  /// **'Old ZFS pool ({p0}) • Wipe first'**
  String bayOldZfsPoolWipeFirst(String p0);

  /// No description provided for @bayWipeOldPool.
  ///
  /// In en, this message translates to:
  /// **'Wipe Old Pool'**
  String get bayWipeOldPool;

  /// No description provided for @baySavedPowerLabelSettingsFor.
  ///
  /// In en, this message translates to:
  /// **'Saved power & label settings for {p0}.'**
  String baySavedPowerLabelSettingsFor(String p0);

  /// No description provided for @bayPowerStandbyBayLabel.
  ///
  /// In en, this message translates to:
  /// **'Power, Standby & Bay Label'**
  String get bayPowerStandbyBayLabel;

  /// No description provided for @bayStandbyApm.
  ///
  /// In en, this message translates to:
  /// **'Standby: {p0} • APM: {p1}'**
  String bayStandbyApm(String p0, String p1);

  /// No description provided for @bayDriveDescriptionBayLabel.
  ///
  /// In en, this message translates to:
  /// **'Drive Description / Bay Label'**
  String get bayDriveDescriptionBayLabel;

  /// No description provided for @bayHddStandbyTimer.
  ///
  /// In en, this message translates to:
  /// **'HDD Standby Timer'**
  String get bayHddStandbyTimer;

  /// No description provided for @bayAlwaysOnRecommended.
  ///
  /// In en, this message translates to:
  /// **'Always On (Recommended)'**
  String get bayAlwaysOnRecommended;

  /// No description provided for @bayAfterMin.
  ///
  /// In en, this message translates to:
  /// **'After {p0} min'**
  String bayAfterMin(String p0);

  /// No description provided for @bayAdvancedPowerManagementApm.
  ///
  /// In en, this message translates to:
  /// **'Advanced Power Management (APM)'**
  String get bayAdvancedPowerManagementApm;

  /// No description provided for @bayDisabledDefault.
  ///
  /// In en, this message translates to:
  /// **'Disabled (Default)'**
  String get bayDisabledDefault;

  /// No description provided for @bayPreviewSave.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save'**
  String get bayPreviewSave;

  /// No description provided for @uiScrollDownForMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'Scroll down for more options'**
  String get uiScrollDownForMoreOptions;

  /// No description provided for @pdUiDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{p0}\"?'**
  String pdUiDelete(String p0);

  /// No description provided for @pdUiRemovesThisSavedServerProfile.
  ///
  /// In en, this message translates to:
  /// **'Removes this saved server profile, stored credentials, pinned TLS fingerprint, and local UI state from this device (TrueNAS data is untouched).'**
  String get pdUiRemovesThisSavedServerProfile;

  /// No description provided for @pdUiReadyToSetUpYour.
  ///
  /// In en, this message translates to:
  /// **'Ready to Set Up Your First Pool'**
  String get pdUiReadyToSetUpYour;

  /// No description provided for @pdUiFollowThe3StepSetup.
  ///
  /// In en, this message translates to:
  /// **'Follow the 3-step setup guide below to create your first pool.'**
  String get pdUiFollowThe3StepSetup;

  /// No description provided for @pdUiDriveSReportedSmartOr.
  ///
  /// In en, this message translates to:
  /// **'{p0} drive(s) reported SMART or thermal warnings — inspect in Storage'**
  String pdUiDriveSReportedSmartOr(String p0);

  /// No description provided for @pdUiDriveSReportedCriticalSmart.
  ///
  /// In en, this message translates to:
  /// **'{p0} drive(s) reported critical SMART anomalies — inspect & back up immediately'**
  String pdUiDriveSReportedCriticalSmart(String p0);

  /// No description provided for @pdUiViewAlertS.
  ///
  /// In en, this message translates to:
  /// **'View {p0} alert(s)'**
  String pdUiViewAlertS(String p0);

  /// No description provided for @pdUiSeeingThisOnceOnYour.
  ///
  /// In en, this message translates to:
  /// **'{p0}\nSeeing this once on your own home LAN is normal for self-signed NAS devices.'**
  String pdUiSeeingThisOnceOnYour(String p0);

  /// No description provided for @pdUiExpiredCertificateNoticeTruenasBuilt.
  ///
  /// In en, this message translates to:
  /// **'Expired certificate notice: TrueNAS built-in self-signed certificates do not auto-renew. If this is your own NAS, trusting this SHA-256 fingerprint still connects over encrypted TLS.'**
  String get pdUiExpiredCertificateNoticeTruenasBuilt;

  /// No description provided for @pdUiSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get pdUiSubject;

  /// No description provided for @pdUiIssuer.
  ///
  /// In en, this message translates to:
  /// **'Issuer'**
  String get pdUiIssuer;

  /// No description provided for @pdUiValid.
  ///
  /// In en, this message translates to:
  /// **'Valid'**
  String get pdUiValid;

  /// No description provided for @pdUiPreviouslyTrustedFingerprintSha256.
  ///
  /// In en, this message translates to:
  /// **'Previously Trusted Fingerprint (SHA-256)'**
  String get pdUiPreviouslyTrustedFingerprintSha256;

  /// No description provided for @pdUiPresentedNewFingerprintSha256.
  ///
  /// In en, this message translates to:
  /// **'Presented New Fingerprint (SHA-256)'**
  String get pdUiPresentedNewFingerprintSha256;

  /// No description provided for @pdUiDestructiveActionThisOperationErases.
  ///
  /// In en, this message translates to:
  /// **'DESTRUCTIVE ACTION: This operation erases, overwrites, or disrupts data/services and cannot be undone!'**
  String get pdUiDestructiveActionThisOperationErases;

  /// No description provided for @pdUiCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy all'**
  String get pdUiCopyAll;

  /// No description provided for @pdUiDestructive.
  ///
  /// In en, this message translates to:
  /// **'DESTRUCTIVE'**
  String get pdUiDestructive;

  /// No description provided for @pdUiIUnderstandTheDestructiveImpact.
  ///
  /// In en, this message translates to:
  /// **'I understand the destructive impact and want to proceed'**
  String get pdUiIUnderstandTheDestructiveImpact;

  /// No description provided for @pdUiTypeToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type \"{p0}\" to confirm'**
  String pdUiTypeToConfirm(String p0);

  /// No description provided for @pdUiWaitingForTruenasMiddleware.
  ///
  /// In en, this message translates to:
  /// **'Waiting for TrueNAS background task…'**
  String get pdUiWaitingForTruenasMiddleware;

  /// No description provided for @pdUiOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get pdUiOk;

  /// No description provided for @pdUi3StepQuickSetupGuide.
  ///
  /// In en, this message translates to:
  /// **'3-Step Quick Setup Guide'**
  String get pdUi3StepQuickSetupGuide;

  /// No description provided for @pdUi3CompletedFinishTheseSteps.
  ///
  /// In en, this message translates to:
  /// **'{p0} / 3 completed • Finish these steps to get your family connected'**
  String pdUi3CompletedFinishTheseSteps(String p0);

  /// No description provided for @pdUiDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get pdUiDismiss;

  /// No description provided for @pdUiFreshNasDetectedCurrentlyIn.
  ///
  /// In en, this message translates to:
  /// **'Fresh NAS detected — currently in Read-Only Inspection mode'**
  String get pdUiFreshNasDetectedCurrentlyIn;

  /// No description provided for @pdUiUnlockFullManagement.
  ///
  /// In en, this message translates to:
  /// **'Unlock Full Management'**
  String get pdUiUnlockFullManagement;

  /// No description provided for @pdUiCreateAProtectedStoragePool.
  ///
  /// In en, this message translates to:
  /// **'Create a Protected Storage Pool'**
  String get pdUiCreateAProtectedStoragePool;

  /// No description provided for @pdUiGroupUnusedDrivesWithDrive.
  ///
  /// In en, this message translates to:
  /// **'Group unused drives with drive-failure protection.'**
  String get pdUiGroupUnusedDrivesWithDrive;

  /// No description provided for @pdUiCreatePool.
  ///
  /// In en, this message translates to:
  /// **'Create Pool'**
  String get pdUiCreatePool;

  /// No description provided for @pdUiAddAFamilySmbAccount.
  ///
  /// In en, this message translates to:
  /// **'Add a Family SMB Account'**
  String get pdUiAddAFamilySmbAccount;

  /// No description provided for @pdUiTruenasDisablesSmbLoginFor.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS disables SMB login for admin; create a daily member account.'**
  String get pdUiTruenasDisablesSmbLoginFor;

  /// No description provided for @pdUiAddMember.
  ///
  /// In en, this message translates to:
  /// **'Add Member'**
  String get pdUiAddMember;

  /// No description provided for @pdUiCreateYourFirstSharedSpace.
  ///
  /// In en, this message translates to:
  /// **'Create Your First Shared Space'**
  String get pdUiCreateYourFirstSharedSpace;

  /// No description provided for @pdUiCreateAFolderAssignPermissions.
  ///
  /// In en, this message translates to:
  /// **'Create a folder, assign permissions, and publish an SMB share in one step.'**
  String get pdUiCreateAFolderAssignPermissions;

  /// No description provided for @pdUiCreateSpace.
  ///
  /// In en, this message translates to:
  /// **'Create Space'**
  String get pdUiCreateSpace;

  /// No description provided for @pdUiTruenasIsOlderThanThe.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS {p0} is older than the recommended 25.10 baseline. Some features may be limited or unavailable; upgrading is recommended.'**
  String pdUiTruenasIsOlderThanThe(String p0);

  /// No description provided for @pdUiOsKeychainUnavailableRunningIn.
  ///
  /// In en, this message translates to:
  /// **'OS Keychain unavailable — running in volatile memory mode (encrypted local backups disabled to prevent data loss).'**
  String get pdUiOsKeychainUnavailableRunningIn;

  /// No description provided for @pdUiConnectionInterruptedReconnectingAttempt5.
  ///
  /// In en, this message translates to:
  /// **'Connection interrupted — reconnecting (attempt {p0}/5)… current view preserved'**
  String pdUiConnectionInterruptedReconnectingAttempt5(String p0);

  /// No description provided for @pdUiUntrustedTlsCertificateEncounteredDuring.
  ///
  /// In en, this message translates to:
  /// **'Untrusted TLS certificate encountered during reconnect — verify fingerprint to resume'**
  String get pdUiUntrustedTlsCertificateEncounteredDuring;

  /// No description provided for @pdUi2faSessionDisconnectedReturnTo.
  ///
  /// In en, this message translates to:
  /// **'2FA session disconnected — return to sign in with a fresh OTP code'**
  String get pdUi2faSessionDisconnectedReturnTo;

  /// No description provided for @pdUiDisconnectedFromTruenasReturnTo.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from TrueNAS — return to sign in to re-authenticate'**
  String get pdUiDisconnectedFromTruenasReturnTo;

  /// No description provided for @pdUiDisconnectedFromTruenasDisplayingCached.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from TrueNAS — displaying cached data'**
  String get pdUiDisconnectedFromTruenasDisplayingCached;

  /// No description provided for @pdUiVerifyCert.
  ///
  /// In en, this message translates to:
  /// **'Verify cert'**
  String get pdUiVerifyCert;

  /// No description provided for @pdUiRetryNow.
  ///
  /// In en, this message translates to:
  /// **'Retry now'**
  String get pdUiRetryNow;

  /// No description provided for @pdUiSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get pdUiSignOut;

  /// No description provided for @uiSwitchOrDisconnectServer.
  ///
  /// In en, this message translates to:
  /// **'Switch or Disconnect Server'**
  String get uiSwitchOrDisconnectServer;

  /// No description provided for @uiAddServer.
  ///
  /// In en, this message translates to:
  /// **'Add Server'**
  String get uiAddServer;

  /// No description provided for @uiDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get uiDisconnect;

  /// No description provided for @uiCurrentlyConnected.
  ///
  /// In en, this message translates to:
  /// **'Currently Connected'**
  String get uiCurrentlyConnected;

  /// No description provided for @uiLocalDemoSandbox.
  ///
  /// In en, this message translates to:
  /// **'Local Demo Sandbox'**
  String get uiLocalDemoSandbox;

  /// No description provided for @uiEditConnection.
  ///
  /// In en, this message translates to:
  /// **'Edit connection'**
  String get uiEditConnection;

  /// No description provided for @uiHostPowerControl.
  ///
  /// In en, this message translates to:
  /// **'Host Power Control'**
  String get uiHostPowerControl;

  /// No description provided for @uiRebootNas.
  ///
  /// In en, this message translates to:
  /// **'Reboot NAS'**
  String get uiRebootNas;

  /// No description provided for @uiShutDownNas.
  ///
  /// In en, this message translates to:
  /// **'Shut Down NAS'**
  String get uiShutDownNas;

  /// No description provided for @uiOtherSavedServers.
  ///
  /// In en, this message translates to:
  /// **'Other Saved Servers ({p0})'**
  String uiOtherSavedServers(String p0);

  /// No description provided for @uiNoOtherSavedServersYet.
  ///
  /// In en, this message translates to:
  /// **'No other saved servers yet. Tap \"Add Server\" below to add another TrueNAS.'**
  String get uiNoOtherSavedServersYet;

  /// No description provided for @uiEditServer.
  ///
  /// In en, this message translates to:
  /// **'Edit server'**
  String get uiEditServer;

  /// No description provided for @fbrFileExceedsInlinePreviewLimit.
  ///
  /// In en, this message translates to:
  /// **'File exceeds inline preview limit ({p0}). Use Download instead.'**
  String fbrFileExceedsInlinePreviewLimit(String p0);

  /// No description provided for @fbrLoadingPreview.
  ///
  /// In en, this message translates to:
  /// **'Loading preview: {p0}…'**
  String fbrLoadingPreview(String p0);

  /// No description provided for @fbrUnableToDecodeImageDownload.
  ///
  /// In en, this message translates to:
  /// **'Unable to decode image; download to view.'**
  String get fbrUnableToDecodeImageDownload;

  /// No description provided for @fbrSaveLocally.
  ///
  /// In en, this message translates to:
  /// **'Save Locally'**
  String get fbrSaveLocally;

  /// No description provided for @fbrCopiedTextToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied text to clipboard'**
  String get fbrCopiedTextToClipboard;

  /// No description provided for @fbrDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {p0}…'**
  String fbrDownloading(String p0);

  /// No description provided for @fbrSavedCleanly.
  ///
  /// In en, this message translates to:
  /// **'Saved \"{p0}\" cleanly.'**
  String fbrSavedCleanly(String p0);

  /// No description provided for @fbrSaveFileLocally.
  ///
  /// In en, this message translates to:
  /// **'Save File Locally'**
  String get fbrSaveFileLocally;

  /// No description provided for @fbrDestinationPath.
  ///
  /// In en, this message translates to:
  /// **'Destination Path'**
  String get fbrDestinationPath;

  /// No description provided for @fbrSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get fbrSave;

  /// No description provided for @fbrSavedTo.
  ///
  /// In en, this message translates to:
  /// **'Saved to {p0}'**
  String fbrSavedTo(String p0);

  /// No description provided for @fbrCreatingFolder.
  ///
  /// In en, this message translates to:
  /// **'Creating folder…'**
  String get fbrCreatingFolder;

  /// No description provided for @fbrFileExceedsThe50Mb.
  ///
  /// In en, this message translates to:
  /// **'File exceeds the 50 MB quick-upload limit. Use SMB share or FileBrowser for large files.'**
  String get fbrFileExceedsThe50Mb;

  /// No description provided for @fbrUploadFile50Mb.
  ///
  /// In en, this message translates to:
  /// **'Upload File (<= 50 MB)'**
  String get fbrUploadFile50Mb;

  /// No description provided for @fbrLocalFilePath.
  ///
  /// In en, this message translates to:
  /// **'Local File Path'**
  String get fbrLocalFilePath;

  /// No description provided for @fbrPathToFileTxt.
  ///
  /// In en, this message translates to:
  /// **'/path/to/file.txt'**
  String get fbrPathToFileTxt;

  /// No description provided for @fbrUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get fbrUpload;

  /// No description provided for @fbrLocalFileNotFound.
  ///
  /// In en, this message translates to:
  /// **'Local file not found.'**
  String get fbrLocalFileNotFound;

  /// No description provided for @fbrUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading {p0}…'**
  String fbrUploading(String p0);

  /// No description provided for @fbrUploaded.
  ///
  /// In en, this message translates to:
  /// **'Uploaded \"{p0}\"'**
  String fbrUploaded(String p0);

  /// No description provided for @fbrBrowseFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse Files: {p0}'**
  String fbrBrowseFiles(String p0);

  /// No description provided for @fbrNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New Folder'**
  String get fbrNewFolder;

  /// No description provided for @fbrQuickViewerUploaderPreviewDownload.
  ///
  /// In en, this message translates to:
  /// **'Quick viewer & uploader (preview, download, new folder, <=50 MB upload without altering ACLs). Note: TrueNAS official API intentionally omits remote rename/delete — install FileBrowser in Apps, or use the SMB mount guide below for bulk edits & large videos.'**
  String get fbrQuickViewerUploaderPreviewDownload;

  /// No description provided for @fbrReadOnlySafeModeBrowse.
  ///
  /// In en, this message translates to:
  /// **'Read-only safe mode: browse, preview images/text, and download without altering files or ACLs (TrueNAS official API also omits remote delete).'**
  String get fbrReadOnlySafeModeBrowse;

  /// No description provided for @fbrOpenFilebrowser.
  ///
  /// In en, this message translates to:
  /// **'Open FileBrowser'**
  String get fbrOpenFilebrowser;

  /// No description provided for @fbrSmbMountGuide.
  ///
  /// In en, this message translates to:
  /// **'SMB Mount Guide'**
  String get fbrSmbMountGuide;

  /// No description provided for @fbrUpOneLevel.
  ///
  /// In en, this message translates to:
  /// **'Up one level'**
  String get fbrUpOneLevel;

  /// No description provided for @fbrFolderFilter.
  ///
  /// In en, this message translates to:
  /// **'Folder Filter'**
  String get fbrFolderFilter;

  /// No description provided for @fbrTruesearchIndex.
  ///
  /// In en, this message translates to:
  /// **'TrueSearch Index'**
  String get fbrTruesearchIndex;

  /// No description provided for @fbrIndexed.
  ///
  /// In en, this message translates to:
  /// **'Indexed ({p0})'**
  String fbrIndexed(String p0);

  /// No description provided for @fbrSearchIndex.
  ///
  /// In en, this message translates to:
  /// **'Search Index'**
  String get fbrSearchIndex;

  /// No description provided for @fbrSearchRecursivelyAcrossSubdirectoriesVia.
  ///
  /// In en, this message translates to:
  /// **'Search recursively across subdirectories via TrueSearch…'**
  String get fbrSearchRecursivelyAcrossSubdirectoriesVia;

  /// No description provided for @fbrFilterFilesInThisFolder.
  ///
  /// In en, this message translates to:
  /// **'Filter files in this folder…'**
  String get fbrFilterFilesInThisFolder;

  /// No description provided for @fbrEnterAFilenameKeywordTo.
  ///
  /// In en, this message translates to:
  /// **'Enter a filename keyword to search across subdirectories'**
  String get fbrEnterAFilenameKeywordTo;

  /// No description provided for @fbrNoMatchingFiles.
  ///
  /// In en, this message translates to:
  /// **'No matching files'**
  String get fbrNoMatchingFiles;

  /// No description provided for @fbrThisFolderIsEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get fbrThisFolderIsEmpty;

  /// No description provided for @fbrFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get fbrFolder;

  /// No description provided for @fbrTapToPreview.
  ///
  /// In en, this message translates to:
  /// **'Tap to preview'**
  String get fbrTapToPreview;

  /// No description provided for @fbrDownloadFile.
  ///
  /// In en, this message translates to:
  /// **'Download file'**
  String get fbrDownloadFile;

  /// No description provided for @fbrEnterAValidFolderName.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid folder name (no / or ..).'**
  String get fbrEnterAValidFolderName;

  /// No description provided for @fbrFolderName.
  ///
  /// In en, this message translates to:
  /// **'Folder Name'**
  String get fbrFolderName;

  /// No description provided for @fbrCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get fbrCreate;

  /// No description provided for @mntPathMustStartWithMnt.
  ///
  /// In en, this message translates to:
  /// **'Path must start with /mnt/<pool>/ and cannot contain \"..\"'**
  String get mntPathMustStartWithMnt;

  /// No description provided for @mntThisPathBelongsToA.
  ///
  /// In en, this message translates to:
  /// **'This path belongs to a Read-Only Protected dataset (complex ACL). Auto-ACL mutation is blocked; pick a writable space or enable read-only mount.'**
  String get mntThisPathBelongsToA;

  /// No description provided for @mntProtectedAutoAclDisabled.
  ///
  /// In en, this message translates to:
  /// **'{p0} (Protected · Auto-ACL disabled)'**
  String mntProtectedAutoAclDisabled(String p0);

  /// No description provided for @mntCustomMntDatasetPath.
  ///
  /// In en, this message translates to:
  /// **'Custom /mnt/ dataset path…'**
  String get mntCustomMntDatasetPath;

  /// No description provided for @mntHostAbsolutePath.
  ///
  /// In en, this message translates to:
  /// **'Host absolute path'**
  String get mntHostAbsolutePath;

  /// No description provided for @mntReadOnlyMountKeepsExisting.
  ///
  /// In en, this message translates to:
  /// **'Read-only mount: keeps existing ACL permissions unchanged.'**
  String get mntReadOnlyMountKeepsExisting;

  /// No description provided for @plsConfigureAutoRefreshRate.
  ///
  /// In en, this message translates to:
  /// **'Configure auto-refresh rate'**
  String get plsConfigureAutoRefreshRate;

  /// No description provided for @plsRefreshAllNow.
  ///
  /// In en, this message translates to:
  /// **'Refresh All Now'**
  String get plsRefreshAllNow;

  /// No description provided for @plsCpuActivity.
  ///
  /// In en, this message translates to:
  /// **'CPU Activity'**
  String get plsCpuActivity;

  /// No description provided for @plsLoad.
  ///
  /// In en, this message translates to:
  /// **'Load {p0}'**
  String plsLoad(String p0);

  /// No description provided for @plsMemoryAppsZfsArcFree.
  ///
  /// In en, this message translates to:
  /// **'Memory (Apps · ZFS ARC · Free)'**
  String get plsMemoryAppsZfsArcFree;

  /// No description provided for @plsSystemApps.
  ///
  /// In en, this message translates to:
  /// **'System/Apps {p0}'**
  String plsSystemApps(String p0);

  /// No description provided for @plsFree.
  ///
  /// In en, this message translates to:
  /// **'Free {p0}'**
  String plsFree(String p0);

  /// No description provided for @plsNic.
  ///
  /// In en, this message translates to:
  /// **'NIC {p0}'**
  String plsNic(String p0);

  /// No description provided for @plsNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get plsNetwork;

  /// No description provided for @plsCores.
  ///
  /// In en, this message translates to:
  /// **'cores'**
  String get plsCores;

  /// No description provided for @plsLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated'**
  String get plsLastUpdated;

  /// No description provided for @tmWizCapturedSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Captured snapshot \"{p0}\"'**
  String tmWizCapturedSnapshot(String p0);

  /// No description provided for @tmWizExposeTheClonedRecoveryFolder.
  ///
  /// In en, this message translates to:
  /// **'Expose the cloned recovery folder via SMB to copy files out'**
  String get tmWizExposeTheClonedRecoveryFolder;

  /// No description provided for @tmWizDeletedHistoricalSnapshotLiveFiles.
  ///
  /// In en, this message translates to:
  /// **'Deleted historical snapshot \"{p0}\" (live files untouched).'**
  String tmWizDeletedHistoricalSnapshotLiveFiles(String p0);

  /// No description provided for @tmWizThisDatasetIsReadOnly.
  ///
  /// In en, this message translates to:
  /// **'This dataset is Read-Only Protected: you can inspect snapshots and run Safe Clone Recovery (non-destructive), while schedule edits and in-place rollback are locked.'**
  String get tmWizThisDatasetIsReadOnly;

  /// No description provided for @tmWizSavePolicy.
  ///
  /// In en, this message translates to:
  /// **'Save Policy'**
  String get tmWizSavePolicy;

  /// No description provided for @tmWizDelta.
  ///
  /// In en, this message translates to:
  /// **'{p0}  •  Delta: {p1}'**
  String tmWizDelta(String p0, String p1);

  /// No description provided for @tmWizDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get tmWizDelete;

  /// No description provided for @tmWizSwapSameBayOfflineFirst.
  ///
  /// In en, this message translates to:
  /// **'Swap Same Bay (Offline First)'**
  String get tmWizSwapSameBayOfflineFirst;

  /// No description provided for @tmWizOnlineReplaceToSpareBay.
  ///
  /// In en, this message translates to:
  /// **'Online Replace to Spare Bay'**
  String get tmWizOnlineReplaceToSpareBay;

  /// No description provided for @tmWizOnlineReplaceKeepsTheAging.
  ///
  /// In en, this message translates to:
  /// **'Online replace keeps the aging drive online while resilvering onto the spare bay, preserving redundancy.'**
  String get tmWizOnlineReplaceKeepsTheAging;

  /// No description provided for @tmWizYourFilesRemainAccessibleDuring.
  ///
  /// In en, this message translates to:
  /// **'Your files remain accessible during resilvering. Large drives may take several hours — do not pull another drive until rebuild completes. Track progress in the top-bar Jobs Queue.'**
  String get tmWizYourFilesRemainAccessibleDuring;

  /// No description provided for @modeSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get modeSimple;

  /// No description provided for @modePro.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get modePro;

  /// No description provided for @modeSwitchToPro.
  ///
  /// In en, this message translates to:
  /// **'Switch to Pro'**
  String get modeSwitchToPro;

  /// No description provided for @modeDismissTip.
  ///
  /// In en, this message translates to:
  /// **'Dismiss tip'**
  String get modeDismissTip;

  /// No description provided for @modeViewingProSectionViaDirect.
  ///
  /// In en, this message translates to:
  /// **'Viewing pro section \"{p0}\" via direct link while in Simple Mode.'**
  String modeViewingProSectionViaDirect(String p0);

  /// No description provided for @modeEnableProMode.
  ///
  /// In en, this message translates to:
  /// **'Enable Pro Mode'**
  String get modeEnableProMode;

  /// No description provided for @deskAutoCare.
  ///
  /// In en, this message translates to:
  /// **'Auto-Care'**
  String get deskAutoCare;

  /// No description provided for @deskChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get deskChecking;

  /// No description provided for @deskAllReady.
  ///
  /// In en, this message translates to:
  /// **'All Ready'**
  String get deskAllReady;

  /// No description provided for @deskPending.
  ///
  /// In en, this message translates to:
  /// **'{p0} pending'**
  String deskPending(String p0);

  /// No description provided for @deskScrubTrimSmart.
  ///
  /// In en, this message translates to:
  /// **'Scrub, TRIM & SMART'**
  String get deskScrubTrimSmart;

  /// No description provided for @deskSecurityBackup.
  ///
  /// In en, this message translates to:
  /// **'Security & Backup'**
  String get deskSecurityBackup;

  /// No description provided for @desk21CheckAudit.
  ///
  /// In en, this message translates to:
  /// **'21-Check Audit'**
  String get desk21CheckAudit;

  /// No description provided for @deskAuditConfigVault.
  ///
  /// In en, this message translates to:
  /// **'Audit & config vault'**
  String get deskAuditConfigVault;

  /// No description provided for @deskSharesApps.
  ///
  /// In en, this message translates to:
  /// **'Shares & Apps'**
  String get deskSharesApps;

  /// No description provided for @deskVmsActive.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} VMs active'**
  String deskVmsActive(String p0, String p1);

  /// No description provided for @deskManageSharedSpaces.
  ///
  /// In en, this message translates to:
  /// **'Manage shared spaces'**
  String get deskManageSharedSpaces;

  /// No description provided for @deskTruenasOs.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS OS'**
  String get deskTruenasOs;

  /// No description provided for @deskUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update {p0}'**
  String deskUpdate(String p0);

  /// No description provided for @deskUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to Date'**
  String get deskUpToDate;

  /// No description provided for @deskSafeBootEnvRollback.
  ///
  /// In en, this message translates to:
  /// **'Safe Boot Env rollback'**
  String get deskSafeBootEnvRollback;

  /// No description provided for @deskBaysSmart.
  ///
  /// In en, this message translates to:
  /// **'Bays & SMART'**
  String get deskBaysSmart;

  /// No description provided for @deskUnusedDriveSReadyOpen.
  ///
  /// In en, this message translates to:
  /// **'{p0} unused drive(s) ready — open Storage to create, expand, or import'**
  String deskUnusedDriveSReadyOpen(String p0);

  /// No description provided for @deskDedup.
  ///
  /// In en, this message translates to:
  /// **'Dedup'**
  String get deskDedup;

  /// No description provided for @deskL2arc.
  ///
  /// In en, this message translates to:
  /// **'L2ARC'**
  String get deskL2arc;

  /// No description provided for @deskSlog.
  ///
  /// In en, this message translates to:
  /// **'SLOG'**
  String get deskSlog;

  /// No description provided for @deskExportedZfsPool.
  ///
  /// In en, this message translates to:
  /// **'Exported ZFS Pool'**
  String get deskExportedZfsPool;

  /// No description provided for @deskUnusedStandby.
  ///
  /// In en, this message translates to:
  /// **'Unused Standby'**
  String get deskUnusedStandby;

  /// No description provided for @deskBootSystem.
  ///
  /// In en, this message translates to:
  /// **'Boot / System'**
  String get deskBootSystem;

  /// No description provided for @deskIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get deskIdle;

  /// No description provided for @deskBoot.
  ///
  /// In en, this message translates to:
  /// **'Boot'**
  String get deskBoot;

  /// No description provided for @deskDrives.
  ///
  /// In en, this message translates to:
  /// **'{p0} drives'**
  String deskDrives(String p0);

  /// No description provided for @deskCrit.
  ///
  /// In en, this message translates to:
  /// **'{p0} crit'**
  String deskCrit(String p0);

  /// No description provided for @deskHealthy.
  ///
  /// In en, this message translates to:
  /// **'{p0} healthy'**
  String deskHealthy(String p0);

  /// No description provided for @deskMaxC.
  ///
  /// In en, this message translates to:
  /// **'max {p0}°C'**
  String deskMaxC(String p0);

  /// No description provided for @deskWarn.
  ///
  /// In en, this message translates to:
  /// **'{p0} Warn'**
  String deskWarn(String p0);

  /// No description provided for @deskOk.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} OK'**
  String deskOk(String p0, String p1);

  /// No description provided for @deskDriveHealthMatrix.
  ///
  /// In en, this message translates to:
  /// **'Drive Health Matrix'**
  String get deskDriveHealthMatrix;

  /// No description provided for @deskOpenBaysSmart.
  ///
  /// In en, this message translates to:
  /// **'Open Bays & SMART'**
  String get deskOpenBaysSmart;

  /// No description provided for @deskAppsVmsProtectionTasksActive.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} apps · {p2}/{p3} VMs · {p4} protection tasks active'**
  String deskAppsVmsProtectionTasksActive(
    String p0,
    String p1,
    String p2,
    String p3,
    String p4,
  );

  /// No description provided for @deskRunningAppsVms.
  ///
  /// In en, this message translates to:
  /// **'Running Apps & VMs'**
  String get deskRunningAppsVms;

  /// No description provided for @deskAll.
  ///
  /// In en, this message translates to:
  /// **'All {p0} >'**
  String deskAll(String p0);

  /// No description provided for @deskNoRunningAppsOrVms.
  ///
  /// In en, this message translates to:
  /// **'No running apps or VMs yet'**
  String get deskNoRunningAppsOrVms;

  /// No description provided for @deskExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get deskExplore;

  /// No description provided for @deskOn.
  ///
  /// In en, this message translates to:
  /// **'{p0} on'**
  String deskOn(String p0);

  /// No description provided for @desk321Protection.
  ///
  /// In en, this message translates to:
  /// **'3-2-1 Protection'**
  String get desk321Protection;

  /// No description provided for @deskManage.
  ///
  /// In en, this message translates to:
  /// **'Manage >'**
  String get deskManage;

  /// No description provided for @deskLocalSnapshots.
  ///
  /// In en, this message translates to:
  /// **'Local Snapshots'**
  String get deskLocalSnapshots;

  /// No description provided for @deskCloudSyncRestic.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync / Restic'**
  String get deskCloudSyncRestic;

  /// No description provided for @deskReplicationRsync.
  ///
  /// In en, this message translates to:
  /// **'Replication / Rsync'**
  String get deskReplicationRsync;

  /// No description provided for @deskActiveWorkloads321.
  ///
  /// In en, this message translates to:
  /// **'Active Workloads & 3-2-1 Protection'**
  String get deskActiveWorkloads321;

  /// No description provided for @deskOpenAppsCenter.
  ///
  /// In en, this message translates to:
  /// **'Open Apps Center'**
  String get deskOpenAppsCenter;

  /// No description provided for @deskNoCredentialWasSavedFor.
  ///
  /// In en, this message translates to:
  /// **'No credential was saved for this profile. Address & username are prefilled — enter your password to reconnect (or enable Keychain Save).'**
  String get deskNoCredentialWasSavedFor;

  /// No description provided for @deskBuiltInDemoSandbox.
  ///
  /// In en, this message translates to:
  /// **'Built-in Demo Sandbox'**
  String get deskBuiltInDemoSandbox;

  /// No description provided for @deskDeleteServer.
  ///
  /// In en, this message translates to:
  /// **'Delete server'**
  String get deskDeleteServer;

  /// No description provided for @deskAutoReconnectLastServerOn.
  ///
  /// In en, this message translates to:
  /// **'Auto-reconnect last server on launch'**
  String get deskAutoReconnectLastServerOn;

  /// No description provided for @deskPoolsBays.
  ///
  /// In en, this message translates to:
  /// **'Pools & Bays'**
  String get deskPoolsBays;

  /// No description provided for @deskDatasetsZvols.
  ///
  /// In en, this message translates to:
  /// **'Datasets & ZVOLs'**
  String get deskDatasetsZvols;

  /// No description provided for @deskBackupSync.
  ///
  /// In en, this message translates to:
  /// **'Backup & Sync'**
  String get deskBackupSync;

  /// No description provided for @deskImportPool.
  ///
  /// In en, this message translates to:
  /// **'Import Pool'**
  String get deskImportPool;

  /// No description provided for @deskDriveSCarryAnExisting.
  ///
  /// In en, this message translates to:
  /// **'{p0} drive(s) carry an existing exported ZFS pool ready for non-destructive import.'**
  String deskDriveSCarryAnExisting(String p0);

  /// No description provided for @deskStorageAutoCareActiveScrub.
  ///
  /// In en, this message translates to:
  /// **'Storage Auto-Care active: Scrub, Auto-TRIM & SMART self-tests ready'**
  String get deskStorageAutoCareActiveScrub;

  /// No description provided for @deskStorageAutoCareScheduledDisk.
  ///
  /// In en, this message translates to:
  /// **'Storage Auto-Care & Scheduled Disk Self-Tests ({p0} pending)'**
  String deskStorageAutoCareScheduledDisk(String p0);

  /// No description provided for @deskChild.
  ///
  /// In en, this message translates to:
  /// **'{p0} child'**
  String deskChild(String p0);

  /// No description provided for @deskSubfolderShares.
  ///
  /// In en, this message translates to:
  /// **'{p0} subfolder shares'**
  String deskSubfolderShares(String p0);

  /// No description provided for @deskInspectParentDataset.
  ///
  /// In en, this message translates to:
  /// **'Inspect Parent Dataset'**
  String get deskInspectParentDataset;

  /// No description provided for @deskSystemInternalDatasets.
  ///
  /// In en, this message translates to:
  /// **'System Internal Datasets ({p0})'**
  String deskSystemInternalDatasets(String p0);

  /// No description provided for @deskIxAppsSystemReadOnly.
  ///
  /// In en, this message translates to:
  /// **'ix-apps / .system (read-only protected)'**
  String get deskIxAppsSystemReadOnly;

  /// No description provided for @deskSubfolder.
  ///
  /// In en, this message translates to:
  /// **'Subfolder · {p0}'**
  String deskSubfolder(String p0);

  /// No description provided for @deskNoSharedSpacesYet.
  ///
  /// In en, this message translates to:
  /// **'No shared spaces yet'**
  String get deskNoSharedSpacesYet;

  /// No description provided for @deskUnlockDataset.
  ///
  /// In en, this message translates to:
  /// **'Unlock Dataset'**
  String get deskUnlockDataset;

  /// No description provided for @deskOpenedShare.
  ///
  /// In en, this message translates to:
  /// **'Opened share {p0}'**
  String deskOpenedShare(String p0);

  /// No description provided for @deskCouldNotLaunchOsSmb.
  ///
  /// In en, this message translates to:
  /// **'Could not launch OS SMB mount. Use \"Family Connection Card\" to connect manually.'**
  String get deskCouldNotLaunchOsSmb;

  /// No description provided for @deskBrowseFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse Files'**
  String get deskBrowseFiles;

  /// No description provided for @deskMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get deskMoreActions;

  /// No description provided for @deskEditShare.
  ///
  /// In en, this message translates to:
  /// **'Edit Share'**
  String get deskEditShare;

  /// No description provided for @deskDatasetProperties.
  ///
  /// In en, this message translates to:
  /// **'Dataset Properties'**
  String get deskDatasetProperties;

  /// No description provided for @deskDeleteSpace.
  ///
  /// In en, this message translates to:
  /// **'Delete Space'**
  String get deskDeleteSpace;

  /// No description provided for @deskSharePath.
  ///
  /// In en, this message translates to:
  /// **'Share path: '**
  String get deskSharePath;

  /// No description provided for @deskParentDataset.
  ///
  /// In en, this message translates to:
  /// **'  •  Parent dataset: '**
  String get deskParentDataset;

  /// No description provided for @deskDataset.
  ///
  /// In en, this message translates to:
  /// **'Dataset: '**
  String get deskDataset;

  /// No description provided for @deskMountpoint.
  ///
  /// In en, this message translates to:
  /// **'  •  Mountpoint: '**
  String get deskMountpoint;

  /// No description provided for @deskParentDatasetUsedAvailable.
  ///
  /// In en, this message translates to:
  /// **'Parent dataset used: {p0} • Available: {p1}'**
  String deskParentDatasetUsedAvailable(String p0, String p1);

  /// No description provided for @deskUsedAvailable.
  ///
  /// In en, this message translates to:
  /// **'Used: {p0} • Available: {p1}'**
  String deskUsedAvailable(String p0, String p1);

  /// No description provided for @deskSmbSharesHostedInThis.
  ///
  /// In en, this message translates to:
  /// **'SMB Shares Hosted in This Dataset ({p0})'**
  String deskSmbSharesHostedInThis(String p0);

  /// No description provided for @deskSubdirectorySmbShare.
  ///
  /// In en, this message translates to:
  /// **'Subdirectory SMB Share'**
  String get deskSubdirectorySmbShare;

  /// No description provided for @deskThisSmbShareExportsSubfolder.
  ///
  /// In en, this message translates to:
  /// **'This SMB share exports subfolder \"{p0}\" inside dataset \"{p1}\". Browsing, SMB mounting, and Family Cards target this subfolder directly; ZFS snapshots and dataset ACLs belong to the parent dataset.'**
  String deskThisSmbShareExportsSubfolder(String p0, String p1);

  /// No description provided for @deskOpenTruenasSmbSettings.
  ///
  /// In en, this message translates to:
  /// **'Open TrueNAS SMB Settings'**
  String get deskOpenTruenasSmbSettings;

  /// No description provided for @deskUserAccessPermissionsSmbAcl.
  ///
  /// In en, this message translates to:
  /// **'User Access Permissions (SMB ACL)'**
  String get deskUserAccessPermissionsSmbAcl;

  /// No description provided for @deskPermissionsSynced.
  ///
  /// In en, this message translates to:
  /// **'Permissions Synced'**
  String get deskPermissionsSynced;

  /// No description provided for @deskSharedFolders.
  ///
  /// In en, this message translates to:
  /// **'Shared Folders'**
  String get deskSharedFolders;

  /// No description provided for @deskNfsBlockS3.
  ///
  /// In en, this message translates to:
  /// **'NFS / Block / S3'**
  String get deskNfsBlockS3;

  /// No description provided for @deskFamilyMembers.
  ///
  /// In en, this message translates to:
  /// **'Family Members'**
  String get deskFamilyMembers;

  /// No description provided for @deskSmbSettings.
  ///
  /// In en, this message translates to:
  /// **'SMB Settings'**
  String get deskSmbSettings;

  /// No description provided for @deskNfsSettings.
  ///
  /// In en, this message translates to:
  /// **'NFS Settings'**
  String get deskNfsSettings;

  /// No description provided for @deskWorkspaceMode.
  ///
  /// In en, this message translates to:
  /// **'Workspace Mode'**
  String get deskWorkspaceMode;

  /// No description provided for @deskProModeAllTruenasAdmin.
  ///
  /// In en, this message translates to:
  /// **'Pro Mode: all TrueNAS admin consoles, ZFS internals & power tools'**
  String get deskProModeAllTruenasAdmin;

  /// No description provided for @deskSimpleModeCalmPlainLanguage.
  ///
  /// In en, this message translates to:
  /// **'Simple Mode: calm plain-language home deck; advanced ops hidden until needed'**
  String get deskSimpleModeCalmPlainLanguage;

  /// No description provided for @deskAlwaysPreviewLowRiskRpc.
  ///
  /// In en, this message translates to:
  /// **'Always Confirm Low-Risk Actions'**
  String get deskAlwaysPreviewLowRiskRpc;

  /// No description provided for @deskWhenOffReversibleActionsRun.
  ///
  /// In en, this message translates to:
  /// **'When off, quick reversible actions run directly with a details button; turn on to confirm every change.'**
  String get deskWhenOffReversibleActionsRun;

  /// No description provided for @deskAutoRefreshFrequency.
  ///
  /// In en, this message translates to:
  /// **'Auto-Refresh Frequency'**
  String get deskAutoRefreshFrequency;

  /// No description provided for @deskLightPulseRefreshesCpuRam.
  ///
  /// In en, this message translates to:
  /// **'Light pulse refreshes CPU, memory & network traffic; pauses automatically in background.'**
  String get deskLightPulseRefreshesCpuRam;

  /// No description provided for @deskScreenCaptureProtection.
  ///
  /// In en, this message translates to:
  /// **'Screen Capture Protection'**
  String get deskScreenCaptureProtection;

  /// No description provided for @deskBlockScreenshotsScreenRecordingAnd.
  ///
  /// In en, this message translates to:
  /// **'Block screenshots/screen recording and hide recent-apps previews (off by default)'**
  String get deskBlockScreenshotsScreenRecordingAnd;

  /// No description provided for @deskInspectOrClearSavedNas.
  ///
  /// In en, this message translates to:
  /// **'Inspect or clear saved NAS profiles and pinned SHA-256 fingerprints'**
  String get deskInspectOrClearSavedNas;

  /// No description provided for @deskResetAllCardFoldStates.
  ///
  /// In en, this message translates to:
  /// **'Reset All Card Fold States'**
  String get deskResetAllCardFoldStates;

  /// No description provided for @deskClearRememberedExpandCollapseStates.
  ///
  /// In en, this message translates to:
  /// **'Clear remembered expand/collapse states across all servers'**
  String get deskClearRememberedExpandCollapseStates;

  /// No description provided for @deskAllCardFoldStatesHave.
  ///
  /// In en, this message translates to:
  /// **'All card fold states have been reset'**
  String get deskAllCardFoldStatesHave;

  /// No description provided for @deskProModeClickForSimple.
  ///
  /// In en, this message translates to:
  /// **'Pro Mode (click for Simple Mode)'**
  String get deskProModeClickForSimple;

  /// No description provided for @deskSimpleModeClickForPro.
  ///
  /// In en, this message translates to:
  /// **'Simple Mode (click for Pro Mode)'**
  String get deskSimpleModeClickForPro;

  /// No description provided for @deskSearch.
  ///
  /// In en, this message translates to:
  /// **'Search {p0}'**
  String deskSearch(String p0);

  /// No description provided for @deskWebui.
  ///
  /// In en, this message translates to:
  /// **'WebUI'**
  String get deskWebui;

  /// No description provided for @mobAutoCare.
  ///
  /// In en, this message translates to:
  /// **'Auto-Care'**
  String get mobAutoCare;

  /// No description provided for @mobReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get mobReady;

  /// No description provided for @mobAudit.
  ///
  /// In en, this message translates to:
  /// **'Audit'**
  String get mobAudit;

  /// No description provided for @mob21Checks.
  ///
  /// In en, this message translates to:
  /// **'21 Checks'**
  String get mob21Checks;

  /// No description provided for @mobOfficialUpdateSafeRollback.
  ///
  /// In en, this message translates to:
  /// **'Official Update (Safe Rollback)'**
  String get mobOfficialUpdateSafeRollback;

  /// No description provided for @mobPreviewUpdate.
  ///
  /// In en, this message translates to:
  /// **'Preview & Update {p0}'**
  String mobPreviewUpdate(String p0);

  /// No description provided for @mobBaysSmart.
  ///
  /// In en, this message translates to:
  /// **'Bays & SMART ›'**
  String get mobBaysSmart;

  /// No description provided for @mobMaxC.
  ///
  /// In en, this message translates to:
  /// **' · max {p0}°C'**
  String mobMaxC(String p0);

  /// No description provided for @mobDrivesCritical.
  ///
  /// In en, this message translates to:
  /// **'{p0} drives · {p1} critical{p2}'**
  String mobDrivesCritical(String p0, String p1, String p2);

  /// No description provided for @mobDrivesOkWarn.
  ///
  /// In en, this message translates to:
  /// **'{p0} drives · {p1} OK · {p2} warn{p3}'**
  String mobDrivesOkWarn(String p0, String p1, String p2, String p3);

  /// No description provided for @mobDrivesAllHealthy.
  ///
  /// In en, this message translates to:
  /// **'{p0} drives · All healthy{p1}'**
  String mobDrivesAllHealthy(String p0, String p1);

  /// No description provided for @mobUnusedDriveSManageIn.
  ///
  /// In en, this message translates to:
  /// **'{p0} unused drive(s) — manage in Storage'**
  String mobUnusedDriveSManageIn(String p0);

  /// No description provided for @mobNoCredentialWasSavedFor.
  ///
  /// In en, this message translates to:
  /// **'No credential was saved for this profile. Address & username are prefilled — enter your password below (or enable Keychain Save).'**
  String get mobNoCredentialWasSavedFor;

  /// No description provided for @mobDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get mobDemo;

  /// No description provided for @mobManageServer.
  ///
  /// In en, this message translates to:
  /// **'Manage server'**
  String get mobManageServer;

  /// No description provided for @mobDeleteServer.
  ///
  /// In en, this message translates to:
  /// **'Delete server'**
  String get mobDeleteServer;

  /// No description provided for @mobNoNasYetTryBuilt.
  ///
  /// In en, this message translates to:
  /// **'No NAS yet? Try Built-in Demo Sandbox'**
  String get mobNoNasYetTryBuilt;

  /// No description provided for @mobUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get mobUnlock;

  /// No description provided for @mobProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get mobProperties;

  /// No description provided for @mobSubfolderSmbShares.
  ///
  /// In en, this message translates to:
  /// **'Subfolder SMB Shares ({p0})'**
  String mobSubfolderSmbShares(String p0);

  /// No description provided for @mobEncryptedLocked.
  ///
  /// In en, this message translates to:
  /// **'Encrypted & locked'**
  String get mobEncryptedLocked;

  /// No description provided for @mobSubfolderShareIn.
  ///
  /// In en, this message translates to:
  /// **'Subfolder share · in {p0}'**
  String mobSubfolderShareIn(String p0);

  /// No description provided for @mobParentUsed.
  ///
  /// In en, this message translates to:
  /// **'{p0} • Parent used {p1}'**
  String mobParentUsed(String p0, String p1);

  /// No description provided for @mobUsed.
  ///
  /// In en, this message translates to:
  /// **'{p0} used • {p1}'**
  String mobUsed(String p0, String p1);

  /// No description provided for @mobMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get mobMore;

  /// No description provided for @mobSmb.
  ///
  /// In en, this message translates to:
  /// **'SMB'**
  String get mobSmb;

  /// No description provided for @mobFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get mobFolders;

  /// No description provided for @mobNfsS3.
  ///
  /// In en, this message translates to:
  /// **'NFS / S3'**
  String get mobNfsS3;

  /// No description provided for @mobNfsBlock.
  ///
  /// In en, this message translates to:
  /// **'NFS/Block'**
  String get mobNfsBlock;

  /// No description provided for @mobUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get mobUsers;

  /// No description provided for @mobFamily.
  ///
  /// In en, this message translates to:
  /// **'Family'**
  String get mobFamily;

  /// No description provided for @mobEmailAlertsUpsAutoShutdown.
  ///
  /// In en, this message translates to:
  /// **'Email alerts & UPS auto-shutdown'**
  String get mobEmailAlertsUpsAutoShutdown;

  /// No description provided for @mobSecurityAuditVault.
  ///
  /// In en, this message translates to:
  /// **'Security Audit & Vault'**
  String get mobSecurityAuditVault;

  /// No description provided for @mob21CheckAuditOsConfig.
  ///
  /// In en, this message translates to:
  /// **'21-check audit & OS config backups'**
  String get mob21CheckAuditOsConfig;

  /// No description provided for @mob2faTls.
  ///
  /// In en, this message translates to:
  /// **'2FA & TLS'**
  String get mob2faTls;

  /// No description provided for @mob2faTotpLoginTlsCertificates.
  ///
  /// In en, this message translates to:
  /// **'2FA TOTP login & TLS certificates'**
  String get mob2faTotpLoginTlsCertificates;

  /// No description provided for @mobNetworkStaticIp.
  ///
  /// In en, this message translates to:
  /// **'Network & Static IP'**
  String get mobNetworkStaticIp;

  /// No description provided for @mobStaticIpDns60sRollback.
  ///
  /// In en, this message translates to:
  /// **'Static IP, DNS & 60s rollback'**
  String get mobStaticIpDns60sRollback;

  /// No description provided for @mobStartStopConfigureServices.
  ///
  /// In en, this message translates to:
  /// **'Start, stop & configure services'**
  String get mobStartStopConfigureServices;

  /// No description provided for @mobCronJobsScriptsBootEnvs.
  ///
  /// In en, this message translates to:
  /// **'Cron jobs, scripts & Boot Envs'**
  String get mobCronJobsScriptsBootEnvs;

  /// No description provided for @mobGeneralKeysApi.
  ///
  /// In en, this message translates to:
  /// **'General, Keys & API'**
  String get mobGeneralKeysApi;

  /// No description provided for @mobTimezoneNtpApiKeysCompat.
  ///
  /// In en, this message translates to:
  /// **'Timezone, NTP, API keys & compat'**
  String get mobTimezoneNtpApiKeysCompat;

  /// No description provided for @mobReadOnlySafetyLock.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Safety Lock'**
  String get mobReadOnlySafetyLock;

  /// No description provided for @mobAlwaysPreviewLowRiskRpc.
  ///
  /// In en, this message translates to:
  /// **'Always Preview Low-Risk RPC'**
  String get mobAlwaysPreviewLowRiskRpc;

  /// No description provided for @mobWhenOffReversibleActionsRun.
  ///
  /// In en, this message translates to:
  /// **'When off, quick reversible actions run directly with a details link.'**
  String get mobWhenOffReversibleActionsRun;

  /// No description provided for @mobPausesInBackgroundToSave.
  ///
  /// In en, this message translates to:
  /// **'Pauses in background to save battery; alert push stays active'**
  String get mobPausesInBackgroundToSave;

  /// No description provided for @mobSavedServersTrustedCertificatesTofu.
  ///
  /// In en, this message translates to:
  /// **'Saved Servers & Trusted Certificates (TOFU)'**
  String get mobSavedServersTrustedCertificatesTofu;

  /// No description provided for @mobRestoreAllPoolShareApp.
  ///
  /// In en, this message translates to:
  /// **'Restore all pool, share & app cards to default collapsed state'**
  String get mobRestoreAllPoolShareApp;

  /// No description provided for @mobAllCardFoldStatesHave.
  ///
  /// In en, this message translates to:
  /// **'All card fold states have been reset'**
  String get mobAllCardFoldStatesHave;

  /// No description provided for @mobLanDirect.
  ///
  /// In en, this message translates to:
  /// **'LAN Direct'**
  String get mobLanDirect;

  /// No description provided for @mobRemoteTls.
  ///
  /// In en, this message translates to:
  /// **'Remote TLS'**
  String get mobRemoteTls;

  /// No description provided for @mobLocalSandbox.
  ///
  /// In en, this message translates to:
  /// **'Local Sandbox'**
  String get mobLocalSandbox;

  /// No description provided for @mobOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get mobOffline;

  /// No description provided for @mobProModeTapForSimple.
  ///
  /// In en, this message translates to:
  /// **'Pro Mode (Tap for Simple Mode)'**
  String get mobProModeTapForSimple;

  /// No description provided for @mobSimpleModeTapForPro.
  ///
  /// In en, this message translates to:
  /// **'Simple Mode (Tap for Pro Mode)'**
  String get mobSimpleModeTapForPro;

  /// No description provided for @mobProMode.
  ///
  /// In en, this message translates to:
  /// **'Pro Mode'**
  String get mobProMode;

  /// No description provided for @mobSimpleMode.
  ///
  /// In en, this message translates to:
  /// **'Simple Mode'**
  String get mobSimpleMode;

  /// No description provided for @mobPro.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get mobPro;

  /// No description provided for @mobSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get mobSimple;

  /// No description provided for @mobHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get mobHome;

  /// No description provided for @mobPools.
  ///
  /// In en, this message translates to:
  /// **'Pools'**
  String get mobPools;

  /// No description provided for @mobDatasets.
  ///
  /// In en, this message translates to:
  /// **'Datasets'**
  String get mobDatasets;

  /// No description provided for @mobProtection.
  ///
  /// In en, this message translates to:
  /// **'Protection'**
  String get mobProtection;

  /// No description provided for @mobBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get mobBackup;

  /// No description provided for @mobDriveSContainAnExisting.
  ///
  /// In en, this message translates to:
  /// **'{p0} drive(s) contain an existing exported ZFS pool ready to import.'**
  String mobDriveSContainAnExisting(String p0);

  /// No description provided for @mobImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get mobImport;

  /// No description provided for @mobManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get mobManage;

  /// No description provided for @opsApiSchemaDriftGuardWrite.
  ///
  /// In en, this message translates to:
  /// **'API Schema Drift Guard ({p0} write RPC(s) auto-locked)'**
  String opsApiSchemaDriftGuardWrite(String p0);

  /// No description provided for @opsBreakingSchemaDifferencesWereDetected.
  ///
  /// In en, this message translates to:
  /// **'Breaking schema differences were detected on {p0}; affected write actions are locked to prevent malformed requests:'**
  String opsBreakingSchemaDifferencesWereDetected(String p0);

  /// No description provided for @opsOpenNativeTruenasWebui.
  ///
  /// In en, this message translates to:
  /// **'Open Native TrueNAS WebUI'**
  String get opsOpenNativeTruenasWebui;

  /// No description provided for @opsScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning…'**
  String get opsScanning;

  /// No description provided for @opsPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get opsPending;

  /// No description provided for @opsLocked.
  ///
  /// In en, this message translates to:
  /// **'{p0} Locked'**
  String opsLocked(String p0);

  /// No description provided for @opsRoScopeOk.
  ///
  /// In en, this message translates to:
  /// **'RO Scope OK'**
  String get opsRoScopeOk;

  /// No description provided for @opsCompatible.
  ///
  /// In en, this message translates to:
  /// **'Compatible'**
  String get opsCompatible;

  /// No description provided for @opsOkRbacHiddenLockedRead.
  ///
  /// In en, this message translates to:
  /// **'{p0} · {p1} OK / {p2} RBAC-hidden / {p3} Locked (read-only account scope)'**
  String opsOkRbacHiddenLockedRead(String p0, String p1, String p2, String p3);

  /// No description provided for @opsOkNoticeLocked.
  ///
  /// In en, this message translates to:
  /// **'{p0} · {p1} OK / {p2} Notice / {p3} Locked'**
  String opsOkNoticeLocked(String p0, String p1, String p2, String p3);

  /// No description provided for @opsIntrospectsYourConnectedTruenasJson.
  ///
  /// In en, this message translates to:
  /// **'Introspects your connected TrueNAS JSON Schema locally and auto-locks breaking write RPCs'**
  String get opsIntrospectsYourConnectedTruenasJson;

  /// No description provided for @opsLiveTruenasApiCompatibilityMatrix.
  ///
  /// In en, this message translates to:
  /// **'Live TrueNAS API Compatibility Matrix'**
  String get opsLiveTruenasApiCompatibilityMatrix;

  /// No description provided for @opsConnectedWithAReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Connected with a read-only / restricted TrueNAS account: core.get_methods omits write RPCs by RBAC policy. Items marked \"RBAC\" are NOT incompatible with {p0}; sign in as Full Admin to audit write schemas.'**
  String opsConnectedWithAReadOnly(String p0);

  /// No description provided for @opsRbac.
  ///
  /// In en, this message translates to:
  /// **'RBAC ({p0})'**
  String opsRbac(String p0);

  /// No description provided for @opsReScanSchema.
  ///
  /// In en, this message translates to:
  /// **'Re-scan Schema'**
  String get opsReScanSchema;

  /// No description provided for @opsLastScanError.
  ///
  /// In en, this message translates to:
  /// **'Last scan error: {p0}'**
  String opsLastScanError(String p0);

  /// No description provided for @opsNoMethodsMatchTheSelected.
  ///
  /// In en, this message translates to:
  /// **'No methods match the selected filter.'**
  String get opsNoMethodsMatchTheSelected;

  /// No description provided for @opsTriggeredCronJob.
  ///
  /// In en, this message translates to:
  /// **'Triggered cron job \"{p0}\"'**
  String opsTriggeredCronJob(String p0);

  /// No description provided for @opsDeletedCronJob.
  ///
  /// In en, this message translates to:
  /// **'Deleted cron job \"{p0}\"'**
  String opsDeletedCronJob(String p0);

  /// No description provided for @opsDeletedInitShutdownScript.
  ///
  /// In en, this message translates to:
  /// **'Deleted init/shutdown script \"{p0}\"'**
  String opsDeletedInitShutdownScript(String p0);

  /// No description provided for @opsSetAsNextBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Set \"{p0}\" as next boot environment'**
  String opsSetAsNextBootEnvironment(String p0);

  /// No description provided for @opsLockedAgainstPruning.
  ///
  /// In en, this message translates to:
  /// **'Locked \"{p0}\" against pruning'**
  String opsLockedAgainstPruning(String p0);

  /// No description provided for @opsUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked \"{p0}\"'**
  String opsUnlocked(String p0);

  /// No description provided for @opsCloneBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Clone Boot Environment \"{p0}\"'**
  String opsCloneBootEnvironment(String p0);

  /// No description provided for @opsNewBootEnvironmentName.
  ///
  /// In en, this message translates to:
  /// **'New Boot Environment Name'**
  String get opsNewBootEnvironmentName;

  /// No description provided for @opsClonedBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Cloned boot environment \"{p0}\"'**
  String opsClonedBootEnvironment(String p0);

  /// No description provided for @opsDeletedBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Deleted boot environment \"{p0}\"'**
  String opsDeletedBootEnvironment(String p0);

  /// No description provided for @opsStartedBootPoolIntegrityScrub.
  ///
  /// In en, this message translates to:
  /// **'Started boot-pool integrity scrub'**
  String get opsStartedBootPoolIntegrityScrub;

  /// No description provided for @opsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get opsRetry;

  /// No description provided for @opsCronJobs.
  ///
  /// In en, this message translates to:
  /// **'{p0} Cron Jobs'**
  String opsCronJobs(String p0);

  /// No description provided for @opsInitScripts.
  ///
  /// In en, this message translates to:
  /// **'{p0} Init Scripts'**
  String opsInitScripts(String p0);

  /// No description provided for @opsBootEnvs.
  ///
  /// In en, this message translates to:
  /// **'{p0} Boot Envs'**
  String opsBootEnvs(String p0);

  /// No description provided for @opsRefreshAutomationBoot.
  ///
  /// In en, this message translates to:
  /// **'Refresh automation & boot'**
  String get opsRefreshAutomationBoot;

  /// No description provided for @opsScheduledCronJobs.
  ///
  /// In en, this message translates to:
  /// **'Scheduled Cron Jobs'**
  String get opsScheduledCronJobs;

  /// No description provided for @opsJobSCustomCommandsRun.
  ///
  /// In en, this message translates to:
  /// **'{p0} job(s) · Custom commands, Run Now, and mail silence toggles'**
  String opsJobSCustomCommandsRun(String p0);

  /// No description provided for @opsNoCustomCronJobsConfigured.
  ///
  /// In en, this message translates to:
  /// **'No custom cron jobs configured.'**
  String get opsNoCustomCronJobsConfigured;

  /// No description provided for @opsPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get opsPaused;

  /// No description provided for @opsPauseCronJob.
  ///
  /// In en, this message translates to:
  /// **'Pause cron job'**
  String get opsPauseCronJob;

  /// No description provided for @opsEnableCronJob.
  ///
  /// In en, this message translates to:
  /// **'Enable cron job'**
  String get opsEnableCronJob;

  /// No description provided for @opsRunNow.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get opsRunNow;

  /// No description provided for @opsUser.
  ///
  /// In en, this message translates to:
  /// **'User: {p0}'**
  String opsUser(String p0);

  /// No description provided for @opsHideStdout.
  ///
  /// In en, this message translates to:
  /// **'Hide stdout'**
  String get opsHideStdout;

  /// No description provided for @opsMailStdout.
  ///
  /// In en, this message translates to:
  /// **'Mail stdout'**
  String get opsMailStdout;

  /// No description provided for @opsAddCronJob.
  ///
  /// In en, this message translates to:
  /// **'Add Cron Job'**
  String get opsAddCronJob;

  /// No description provided for @opsInitShutdownScripts.
  ///
  /// In en, this message translates to:
  /// **'Init / Shutdown Scripts'**
  String get opsInitShutdownScripts;

  /// No description provided for @opsScriptSPreinitPostinitShutdown.
  ///
  /// In en, this message translates to:
  /// **'{p0} script(s) · PREINIT / POSTINIT / SHUTDOWN lifecycle hooks'**
  String opsScriptSPreinitPostinitShutdown(String p0);

  /// No description provided for @opsNoInitOrShutdownScripts.
  ///
  /// In en, this message translates to:
  /// **'No init or shutdown scripts yet.'**
  String get opsNoInitOrShutdownScripts;

  /// No description provided for @opsPreinit.
  ///
  /// In en, this message translates to:
  /// **'PREINIT'**
  String get opsPreinit;

  /// No description provided for @opsShutdown.
  ///
  /// In en, this message translates to:
  /// **'SHUTDOWN'**
  String get opsShutdown;

  /// No description provided for @opsPostinit.
  ///
  /// In en, this message translates to:
  /// **'POSTINIT'**
  String get opsPostinit;

  /// No description provided for @opsTimeoutS.
  ///
  /// In en, this message translates to:
  /// **'Timeout {p0}s'**
  String opsTimeoutS(String p0);

  /// No description provided for @opsAddInitShutdownScript.
  ///
  /// In en, this message translates to:
  /// **'Add Init/Shutdown Script'**
  String get opsAddInitShutdownScript;

  /// No description provided for @opsBootEnvironmentsBootPool.
  ///
  /// In en, this message translates to:
  /// **'Boot Environments & Boot Pool'**
  String get opsBootEnvironmentsBootPool;

  /// No description provided for @opsBootSnapshotSForInstant.
  ///
  /// In en, this message translates to:
  /// **'{p0} {p1} · {p2} boot snapshot(s) for instant OS rollback'**
  String opsBootSnapshotSForInstant(String p0, String p1, String p2);

  /// No description provided for @opsScrubBootPool.
  ///
  /// In en, this message translates to:
  /// **'Scrub Boot Pool'**
  String get opsScrubBootPool;

  /// No description provided for @opsActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get opsActive;

  /// No description provided for @opsOnReboot.
  ///
  /// In en, this message translates to:
  /// **'On Reboot'**
  String get opsOnReboot;

  /// No description provided for @opsKept.
  ///
  /// In en, this message translates to:
  /// **'Kept'**
  String get opsKept;

  /// No description provided for @opsHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get opsHistory;

  /// No description provided for @opsActiveNow.
  ///
  /// In en, this message translates to:
  /// **'Active Now'**
  String get opsActiveNow;

  /// No description provided for @opsNextReboot.
  ///
  /// In en, this message translates to:
  /// **'Next Reboot'**
  String get opsNextReboot;

  /// No description provided for @opsProtectedKeep.
  ///
  /// In en, this message translates to:
  /// **'Protected (Keep)'**
  String get opsProtectedKeep;

  /// No description provided for @opsActivateOnReboot.
  ///
  /// In en, this message translates to:
  /// **'Activate on Reboot'**
  String get opsActivateOnReboot;

  /// No description provided for @opsUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get opsUnlock;

  /// No description provided for @opsKeepLock.
  ///
  /// In en, this message translates to:
  /// **'Keep / Lock'**
  String get opsKeepLock;

  /// No description provided for @opsClone.
  ///
  /// In en, this message translates to:
  /// **'Clone'**
  String get opsClone;

  /// No description provided for @opsDeleteHistoricalBootEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Delete historical boot environment'**
  String get opsDeleteHistoricalBootEnvironment;

  /// No description provided for @opsActiveNextBootOrKept.
  ///
  /// In en, this message translates to:
  /// **'Active, next-boot, or kept boot environments cannot be deleted'**
  String get opsActiveNextBootOrKept;

  /// No description provided for @opsCronJobSaved.
  ///
  /// In en, this message translates to:
  /// **'Cron job saved'**
  String get opsCronJobSaved;

  /// No description provided for @opsEditCronJob.
  ///
  /// In en, this message translates to:
  /// **'Edit Cron Job'**
  String get opsEditCronJob;

  /// No description provided for @opsDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get opsDescription;

  /// No description provided for @opsEGDailyCacheCleanup.
  ///
  /// In en, this message translates to:
  /// **'e.g. Daily cache cleanup'**
  String get opsEGDailyCacheCleanup;

  /// No description provided for @opsShellCommand.
  ///
  /// In en, this message translates to:
  /// **'Shell Command'**
  String get opsShellCommand;

  /// No description provided for @opsCommandIsRequired.
  ///
  /// In en, this message translates to:
  /// **'Command is required'**
  String get opsCommandIsRequired;

  /// No description provided for @opsRunAsUser.
  ///
  /// In en, this message translates to:
  /// **'Run As User'**
  String get opsRunAsUser;

  /// No description provided for @opsSchedulePresets.
  ///
  /// In en, this message translates to:
  /// **'Schedule Presets'**
  String get opsSchedulePresets;

  /// No description provided for @opsHourly.
  ///
  /// In en, this message translates to:
  /// **'Hourly'**
  String get opsHourly;

  /// No description provided for @opsDaily0300.
  ///
  /// In en, this message translates to:
  /// **'Daily 03:00'**
  String get opsDaily0300;

  /// No description provided for @opsSundays0200.
  ///
  /// In en, this message translates to:
  /// **'Sundays 02:00'**
  String get opsSundays0200;

  /// No description provided for @opsMin.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get opsMin;

  /// No description provided for @opsHr.
  ///
  /// In en, this message translates to:
  /// **'Hr'**
  String get opsHr;

  /// No description provided for @opsDom.
  ///
  /// In en, this message translates to:
  /// **'DoM'**
  String get opsDom;

  /// No description provided for @opsMon.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get opsMon;

  /// No description provided for @opsDow.
  ///
  /// In en, this message translates to:
  /// **'DoW'**
  String get opsDow;

  /// No description provided for @opsCronJobEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable this cron job'**
  String get opsCronJobEnabled;

  /// No description provided for @opsHideStdoutAvoidAlertMail.
  ///
  /// In en, this message translates to:
  /// **'Hide stdout (avoid alert mail spam)'**
  String get opsHideStdoutAvoidAlertMail;

  /// No description provided for @opsHideStderr.
  ///
  /// In en, this message translates to:
  /// **'Hide stderr'**
  String get opsHideStderr;

  /// No description provided for @opsInitShutdownScriptSaved.
  ///
  /// In en, this message translates to:
  /// **'Init/Shutdown script saved'**
  String get opsInitShutdownScriptSaved;

  /// No description provided for @opsEditInitShutdownScript.
  ///
  /// In en, this message translates to:
  /// **'Edit Init / Shutdown Script'**
  String get opsEditInitShutdownScript;

  /// No description provided for @opsUsefulQuickTemplates.
  ///
  /// In en, this message translates to:
  /// **'Useful Quick Templates'**
  String get opsUsefulQuickTemplates;

  /// No description provided for @opsEnableWakeOnLanOn.
  ///
  /// In en, this message translates to:
  /// **'Enable Wake-on-LAN on Boot'**
  String get opsEnableWakeOnLanOn;

  /// No description provided for @opsEnableWakeOnLan.
  ///
  /// In en, this message translates to:
  /// **'Enable Wake-on-LAN'**
  String get opsEnableWakeOnLan;

  /// No description provided for @opsTuneVmSwappiness10.
  ///
  /// In en, this message translates to:
  /// **'Tune vm.swappiness=10'**
  String get opsTuneVmSwappiness10;

  /// No description provided for @opsTriggerPhase.
  ///
  /// In en, this message translates to:
  /// **'Trigger Phase'**
  String get opsTriggerPhase;

  /// No description provided for @opsPreInitPreinit.
  ///
  /// In en, this message translates to:
  /// **'Pre-Init (PREINIT)'**
  String get opsPreInitPreinit;

  /// No description provided for @opsPostInitPostinit.
  ///
  /// In en, this message translates to:
  /// **'Post-Init (POSTINIT)'**
  String get opsPostInitPostinit;

  /// No description provided for @opsShutdownShutdown.
  ///
  /// In en, this message translates to:
  /// **'Shutdown (SHUTDOWN)'**
  String get opsShutdownShutdown;

  /// No description provided for @opsType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get opsType;

  /// No description provided for @opsCommandCommand.
  ///
  /// In en, this message translates to:
  /// **'Command (COMMAND)'**
  String get opsCommandCommand;

  /// No description provided for @opsScriptFileScript.
  ///
  /// In en, this message translates to:
  /// **'Script File (SCRIPT)'**
  String get opsScriptFileScript;

  /// No description provided for @opsRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get opsRequired;

  /// No description provided for @opsScriptPath.
  ///
  /// In en, this message translates to:
  /// **'Script Path'**
  String get opsScriptPath;

  /// No description provided for @opsComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get opsComment;

  /// No description provided for @opsPleaseEnterAQuotaGreater.
  ///
  /// In en, this message translates to:
  /// **'Please enter a quota greater than 0 GB.'**
  String get opsPleaseEnterAQuotaGreater;

  /// No description provided for @opsUpdatedPropertiesFor.
  ///
  /// In en, this message translates to:
  /// **'Updated properties for \"{p0}\".'**
  String opsUpdatedPropertiesFor(String p0);

  /// No description provided for @opsPleaseEnterTheEncryptionPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Please enter the encryption passphrase or hex key.'**
  String get opsPleaseEnterTheEncryptionPassphrase;

  /// No description provided for @opsEncryptedDatasetUnlockedMounted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted dataset \"{p0}\" unlocked & mounted!'**
  String opsEncryptedDatasetUnlockedMounted(String p0);

  /// No description provided for @opsEncryptedDatasetLocked.
  ///
  /// In en, this message translates to:
  /// **'Encrypted dataset \"{p0}\" locked.'**
  String opsEncryptedDatasetLocked(String p0);

  /// No description provided for @opsUsed.
  ///
  /// In en, this message translates to:
  /// **'Used'**
  String get opsUsed;

  /// No description provided for @opsAvail.
  ///
  /// In en, this message translates to:
  /// **'Avail'**
  String get opsAvail;

  /// No description provided for @opsEncryptedDatasetLockedUnlockRequired.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Dataset Locked (Unlock Required)'**
  String get opsEncryptedDatasetLockedUnlockRequired;

  /// No description provided for @opsEncryptedDatasetUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Dataset Unlocked'**
  String get opsEncryptedDatasetUnlocked;

  /// No description provided for @opsPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get opsPassphrase;

  /// No description provided for @opsHexKey.
  ///
  /// In en, this message translates to:
  /// **'Hex Key'**
  String get opsHexKey;

  /// No description provided for @opsEncryptionPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Encryption Passphrase'**
  String get opsEncryptionPassphrase;

  /// No description provided for @ops64CharHexEncryptionKey.
  ///
  /// In en, this message translates to:
  /// **'64-Char Hex Encryption Key'**
  String get ops64CharHexEncryptionKey;

  /// No description provided for @opsAlsoUnlockChildDatasetsRecursively.
  ///
  /// In en, this message translates to:
  /// **'Also unlock child datasets recursively'**
  String get opsAlsoUnlockChildDatasetsRecursively;

  /// No description provided for @opsPreviewUnlock.
  ///
  /// In en, this message translates to:
  /// **'Preview & Unlock'**
  String get opsPreviewUnlock;

  /// No description provided for @opsEncryptionKeyIsLoadedIn.
  ///
  /// In en, this message translates to:
  /// **'Encryption key is loaded in TrueNAS RAM; shares and apps can access files.'**
  String get opsEncryptionKeyIsLoadedIn;

  /// No description provided for @opsLockUnmount.
  ///
  /// In en, this message translates to:
  /// **'Lock & Unmount'**
  String get opsLockUnmount;

  /// No description provided for @opsQuotaPerformanceTuning.
  ///
  /// In en, this message translates to:
  /// **'Quota & Performance Tuning'**
  String get opsQuotaPerformanceTuning;

  /// No description provided for @opsDescriptionComments.
  ///
  /// In en, this message translates to:
  /// **'Description / Comments'**
  String get opsDescriptionComments;

  /// No description provided for @opsUnlimitedQuotaSharePoolFree.
  ///
  /// In en, this message translates to:
  /// **'Unlimited Quota (Share Pool Free Space)'**
  String get opsUnlimitedQuotaSharePoolFree;

  /// No description provided for @opsDatasetQuotaGb.
  ///
  /// In en, this message translates to:
  /// **'Dataset Quota (GB)'**
  String get opsDatasetQuotaGb;

  /// No description provided for @opsScenarioPresetsCompressionRecordsize.
  ///
  /// In en, this message translates to:
  /// **'Scenario Presets (Compression & Recordsize)'**
  String get opsScenarioPresetsCompressionRecordsize;

  /// No description provided for @opsGeneralLz4128k.
  ///
  /// In en, this message translates to:
  /// **'General (LZ4 • 128K)'**
  String get opsGeneralLz4128k;

  /// No description provided for @opsMediaLz41m.
  ///
  /// In en, this message translates to:
  /// **'Media (LZ4 • 1M)'**
  String get opsMediaLz41m;

  /// No description provided for @opsArchiveZstd128k.
  ///
  /// In en, this message translates to:
  /// **'Archive (ZSTD • 128K)'**
  String get opsArchiveZstd128k;

  /// No description provided for @opsDatabaseLz416k.
  ///
  /// In en, this message translates to:
  /// **'Database (LZ4 • 16K)'**
  String get opsDatabaseLz416k;

  /// No description provided for @opsCompression.
  ///
  /// In en, this message translates to:
  /// **'Compression'**
  String get opsCompression;

  /// No description provided for @opsRecordsize.
  ///
  /// In en, this message translates to:
  /// **'Recordsize'**
  String get opsRecordsize;

  /// No description provided for @opsPreviewSaveDataset.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save Dataset'**
  String get opsPreviewSaveDataset;

  /// No description provided for @opsEntered60sTestWindowClick.
  ///
  /// In en, this message translates to:
  /// **'Entered 60s test window: click \"Keep Changes\" once verified'**
  String get opsEntered60sTestWindowClick;

  /// No description provided for @opsGlobalNetworkSettingsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Global network settings updated'**
  String get opsGlobalNetworkSettingsUpdated;

  /// No description provided for @opsStagedRemovalOfTestChanges.
  ///
  /// In en, this message translates to:
  /// **'Staged removal of \"{p0}\" — test changes to apply'**
  String opsStagedRemovalOfTestChanges(String p0);

  /// No description provided for @opsDeletedStaticRoute.
  ///
  /// In en, this message translates to:
  /// **'Deleted static route {p0}'**
  String opsDeletedStaticRoute(String p0);

  /// No description provided for @opsAntiLockoutCountdownSIs.
  ///
  /// In en, this message translates to:
  /// **'Anti-lockout countdown ({p0}s) is pinned at the top of the window.'**
  String opsAntiLockoutCountdownSIs(String p0);

  /// No description provided for @opsYouHaveStagedNetworkInterface.
  ///
  /// In en, this message translates to:
  /// **'You have staged network interface changes'**
  String get opsYouHaveStagedNetworkInterface;

  /// No description provided for @opsChangesAreSafelyStagedWithout.
  ///
  /// In en, this message translates to:
  /// **'Changes are safely staged without disrupting traffic. Click \"Test Changes\" to apply with 60-second auto-rollback safety.'**
  String get opsChangesAreSafelyStagedWithout;

  /// No description provided for @opsTestChanges60sAutoRollback.
  ///
  /// In en, this message translates to:
  /// **'Test Changes (60s Auto-Rollback)'**
  String get opsTestChanges60sAutoRollback;

  /// No description provided for @opsDiscardDraft.
  ///
  /// In en, this message translates to:
  /// **'Discard Draft'**
  String get opsDiscardDraft;

  /// No description provided for @opsMgmtNic.
  ///
  /// In en, this message translates to:
  /// **'Mgmt NIC: {p0}'**
  String opsMgmtNic(String p0);

  /// No description provided for @opsMgmtConnected.
  ///
  /// In en, this message translates to:
  /// **'Mgmt Connected'**
  String get opsMgmtConnected;

  /// No description provided for @opsInterfaces.
  ///
  /// In en, this message translates to:
  /// **'{p0} Interfaces'**
  String opsInterfaces(String p0);

  /// No description provided for @opsVmBridgeBr0Wizard.
  ///
  /// In en, this message translates to:
  /// **'VM Bridge br0 Wizard'**
  String get opsVmBridgeBr0Wizard;

  /// No description provided for @opsNewInterface.
  ///
  /// In en, this message translates to:
  /// **'New Interface'**
  String get opsNewInterface;

  /// No description provided for @opsNetworkInterfacesBridges.
  ///
  /// In en, this message translates to:
  /// **'Network Interfaces & Bridges'**
  String get opsNetworkInterfacesBridges;

  /// No description provided for @opsNetworkInterfaceStaticIp.
  ///
  /// In en, this message translates to:
  /// **'Network Interface & Static IP'**
  String get opsNetworkInterfaceStaticIp;

  /// No description provided for @opsInterfaceSStaticIpDhcp.
  ///
  /// In en, this message translates to:
  /// **'{p0} interface(s) · Static IP / DHCP / Bridge with 60s rollback protection'**
  String opsInterfaceSStaticIpDhcp(String p0);

  /// No description provided for @opsConfigureStaticLanIpWith.
  ///
  /// In en, this message translates to:
  /// **'Configure static LAN IP with 60s auto-rollback protection'**
  String get opsConfigureStaticLanIpWith;

  /// No description provided for @opsNoIp.
  ///
  /// In en, this message translates to:
  /// **'No IP'**
  String get opsNoIp;

  /// No description provided for @opsEditInterface.
  ///
  /// In en, this message translates to:
  /// **'Edit Interface'**
  String get opsEditInterface;

  /// No description provided for @opsStaticIp.
  ///
  /// In en, this message translates to:
  /// **'Static IP'**
  String get opsStaticIp;

  /// No description provided for @opsMembers.
  ///
  /// In en, this message translates to:
  /// **'Members: {p0}'**
  String opsMembers(String p0);

  /// No description provided for @opsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get opsDelete;

  /// No description provided for @opsGlobalNetworkHostnameDnsGateway.
  ///
  /// In en, this message translates to:
  /// **'Global Network (Hostname / DNS / Gateway)'**
  String get opsGlobalNetworkHostnameDnsGateway;

  /// No description provided for @opsQuickPublicDnsPresets.
  ///
  /// In en, this message translates to:
  /// **'Quick Public DNS Presets'**
  String get opsQuickPublicDnsPresets;

  /// No description provided for @opsAlidns223555.
  ///
  /// In en, this message translates to:
  /// **'AliDNS (223.5.5.5)'**
  String get opsAlidns223555;

  /// No description provided for @opsDnspod119292929.
  ///
  /// In en, this message translates to:
  /// **'DNSPod (119.29.29.29)'**
  String get opsDnspod119292929;

  /// No description provided for @opsHostname.
  ///
  /// In en, this message translates to:
  /// **'Hostname'**
  String get opsHostname;

  /// No description provided for @opsDomain.
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get opsDomain;

  /// No description provided for @opsIpv4DefaultGateway.
  ///
  /// In en, this message translates to:
  /// **'IPv4 Default Gateway'**
  String get opsIpv4DefaultGateway;

  /// No description provided for @opsIpv6DefaultGateway.
  ///
  /// In en, this message translates to:
  /// **'IPv6 Default Gateway'**
  String get opsIpv6DefaultGateway;

  /// No description provided for @opsNameserver1.
  ///
  /// In en, this message translates to:
  /// **'Nameserver 1'**
  String get opsNameserver1;

  /// No description provided for @opsNameserver2.
  ///
  /// In en, this message translates to:
  /// **'Nameserver 2'**
  String get opsNameserver2;

  /// No description provided for @opsNameserver3Optional.
  ///
  /// In en, this message translates to:
  /// **'Nameserver 3 (optional)'**
  String get opsNameserver3Optional;

  /// No description provided for @opsHttpProxyOptional.
  ///
  /// In en, this message translates to:
  /// **'HTTP Proxy (optional)'**
  String get opsHttpProxyOptional;

  /// No description provided for @opsPreviewSaveGlobalConfig.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save Global Config'**
  String get opsPreviewSaveGlobalConfig;

  /// No description provided for @opsStaticRoutes.
  ///
  /// In en, this message translates to:
  /// **'Static Routes'**
  String get opsStaticRoutes;

  /// No description provided for @opsStaticRouteSForMulti.
  ///
  /// In en, this message translates to:
  /// **'{p0} static route(s) for multi-subnet & gateway routing'**
  String opsStaticRouteSForMulti(String p0);

  /// No description provided for @opsNoCustomStaticRoutesConfigured.
  ///
  /// In en, this message translates to:
  /// **'No custom static routes configured.'**
  String get opsNoCustomStaticRoutesConfigured;

  /// No description provided for @opsEditRoute.
  ///
  /// In en, this message translates to:
  /// **'Edit route'**
  String get opsEditRoute;

  /// No description provided for @opsDeleteRoute.
  ///
  /// In en, this message translates to:
  /// **'Delete route'**
  String get opsDeleteRoute;

  /// No description provided for @opsAddStaticRoute.
  ///
  /// In en, this message translates to:
  /// **'Add Static Route'**
  String get opsAddStaticRoute;

  /// No description provided for @opsStageBridgeEnter60sTest.
  ///
  /// In en, this message translates to:
  /// **'Stage Bridge {p0} & Enter 60s Test Window'**
  String opsStageBridgeEnter60sTest(String p0);

  /// No description provided for @opsStagesBridgeOnAndStarts.
  ///
  /// In en, this message translates to:
  /// **'Stages bridge {p0} on {p1} and starts the 60s auto-rollback test window in a single confirmation.'**
  String opsStagesBridgeOnAndStarts(String p0, String p1);

  /// No description provided for @opsBridgeEntered60sTestWindow.
  ///
  /// In en, this message translates to:
  /// **'Bridge {p0} entered 60s test window: click \"Keep Changes\" once verified'**
  String opsBridgeEntered60sTestWindow(String p0);

  /// No description provided for @opsBridgeStagedClickTestChanges.
  ///
  /// In en, this message translates to:
  /// **'Bridge {p0} staged! Click \"Test Changes (60s Auto-Rollback)\" at the top to apply.'**
  String opsBridgeStagedClickTestChanges(String p0);

  /// No description provided for @opsVmBridgeBr0OneClick.
  ///
  /// In en, this message translates to:
  /// **'VM Bridge (br0) One-Click Wizard'**
  String get opsVmBridgeBr0OneClick;

  /// No description provided for @opsMigratesYourPhysicalNicIp.
  ///
  /// In en, this message translates to:
  /// **'Migrates your physical NIC IP to a bridge so VMs can reach the TrueNAS host seamlessly'**
  String get opsMigratesYourPhysicalNicIp;

  /// No description provided for @opsNoPhysicalNetworkInterfacesAvailable.
  ///
  /// In en, this message translates to:
  /// **'No physical network interfaces available for bridging.'**
  String get opsNoPhysicalNetworkInterfacesAvailable;

  /// No description provided for @opsPhysicalNicToBridge.
  ///
  /// In en, this message translates to:
  /// **'Physical NIC to Bridge'**
  String get opsPhysicalNicToBridge;

  /// No description provided for @opsNewBridgeName.
  ///
  /// In en, this message translates to:
  /// **'New Bridge Name'**
  String get opsNewBridgeName;

  /// No description provided for @opsMustStartWithBrFollowed.
  ///
  /// In en, this message translates to:
  /// **'Must start with br followed by digits (e.g. br0)'**
  String get opsMustStartWithBrFollowed;

  /// No description provided for @opsBridgeStaticIpv4.
  ///
  /// In en, this message translates to:
  /// **'Bridge Static IPv4'**
  String get opsBridgeStaticIpv4;

  /// No description provided for @opsEnter60sAntiLockoutTest.
  ///
  /// In en, this message translates to:
  /// **'Enter 60s anti-lockout test window immediately (single confirmation)'**
  String get opsEnter60sAntiLockoutTest;

  /// No description provided for @opsTruenasAutomaticallyRollsBackIf.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS automatically rolls back if you do not click \"Keep Changes\" within 60 seconds.'**
  String get opsTruenasAutomaticallyRollsBackIf;

  /// No description provided for @opsReviewStart60sTest.
  ///
  /// In en, this message translates to:
  /// **'Review & Start 60s Test'**
  String get opsReviewStart60sTest;

  /// No description provided for @opsPreviewStageBridge.
  ///
  /// In en, this message translates to:
  /// **'Preview & Stage Bridge'**
  String get opsPreviewStageBridge;

  /// No description provided for @opsStagedClickTestChangesAt.
  ///
  /// In en, this message translates to:
  /// **'Staged \"{p0}\" — click \"Test Changes\" at the top to apply'**
  String opsStagedClickTestChangesAt(String p0);

  /// No description provided for @opsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit {p0}'**
  String opsEdit(String p0);

  /// No description provided for @opsCreateVirtualInterface.
  ///
  /// In en, this message translates to:
  /// **'Create Virtual Interface'**
  String get opsCreateVirtualInterface;

  /// No description provided for @opsChangesAreStagedSafelyBefore.
  ///
  /// In en, this message translates to:
  /// **'Changes are staged safely before 60-second test commit'**
  String get opsChangesAreStagedSafelyBefore;

  /// No description provided for @opsInterfaceType.
  ///
  /// In en, this message translates to:
  /// **'Interface Type'**
  String get opsInterfaceType;

  /// No description provided for @opsInterfaceName.
  ///
  /// In en, this message translates to:
  /// **'Interface Name'**
  String get opsInterfaceName;

  /// No description provided for @opsEnableIpv4Dhcp.
  ///
  /// In en, this message translates to:
  /// **'Enable IPv4 DHCP'**
  String get opsEnableIpv4Dhcp;

  /// No description provided for @opsEnableIpv6AutoSlaac.
  ///
  /// In en, this message translates to:
  /// **'Enable IPv6 Auto (SLAAC)'**
  String get opsEnableIpv6AutoSlaac;

  /// No description provided for @opsStaticIpAliasesOneCidr.
  ///
  /// In en, this message translates to:
  /// **'Static IP Aliases (one CIDR per line)'**
  String get opsStaticIpAliasesOneCidr;

  /// No description provided for @opsStandard1500Jumbo9000.
  ///
  /// In en, this message translates to:
  /// **'Standard 1500, Jumbo 9000'**
  String get opsStandard1500Jumbo9000;

  /// No description provided for @opsVlanParentInterface.
  ///
  /// In en, this message translates to:
  /// **'VLAN Parent Interface'**
  String get opsVlanParentInterface;

  /// No description provided for @opsVlanTag14094.
  ///
  /// In en, this message translates to:
  /// **'VLAN Tag (1-4094)'**
  String get opsVlanTag14094;

  /// No description provided for @opsEnterAValidVlanTag.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid VLAN tag (1-4094)'**
  String get opsEnterAValidVlanTag;

  /// No description provided for @opsBridgeMembers.
  ///
  /// In en, this message translates to:
  /// **'Bridge Members'**
  String get opsBridgeMembers;

  /// No description provided for @opsPreviewStage.
  ///
  /// In en, this message translates to:
  /// **'Preview & Stage'**
  String get opsPreviewStage;

  /// No description provided for @opsStaticRouteSaved.
  ///
  /// In en, this message translates to:
  /// **'Static route saved'**
  String get opsStaticRouteSaved;

  /// No description provided for @opsEditStaticRoute.
  ///
  /// In en, this message translates to:
  /// **'Edit Static Route'**
  String get opsEditStaticRoute;

  /// No description provided for @opsDestinationCidr.
  ///
  /// In en, this message translates to:
  /// **'Destination (CIDR)'**
  String get opsDestinationCidr;

  /// No description provided for @opsGatewayIp.
  ///
  /// In en, this message translates to:
  /// **'Gateway IP'**
  String get opsGatewayIp;

  /// No description provided for @opsDescriptionOptional.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get opsDescriptionOptional;

  /// No description provided for @opsPleaseFillInBothFrom.
  ///
  /// In en, this message translates to:
  /// **'Please fill in both From Email and Outgoing SMTP Server.'**
  String get opsPleaseFillInBothFrom;

  /// No description provided for @opsEmailAlertNotificationSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Email & alert notification settings saved! Click \"Send Test Email\" to verify.'**
  String get opsEmailAlertNotificationSettingsSaved;

  /// No description provided for @opsTestEmailSentSuccessfullyCheck.
  ///
  /// In en, this message translates to:
  /// **'Test email sent successfully! Check your inbox.'**
  String get opsTestEmailSentSuccessfullyCheck;

  /// No description provided for @opsAddAlertClassPolicyRule.
  ///
  /// In en, this message translates to:
  /// **'Add Alert Class Policy Rule'**
  String get opsAddAlertClassPolicyRule;

  /// No description provided for @opsChooseACommonTruenasAlert.
  ///
  /// In en, this message translates to:
  /// **'Choose a common TrueNAS alert class or enter one manually to customize frequency (e.g. NEVER to mute noisy notices).'**
  String get opsChooseACommonTruenasAlert;

  /// No description provided for @opsAlertClassName.
  ///
  /// In en, this message translates to:
  /// **'Alert Class Name'**
  String get opsAlertClassName;

  /// No description provided for @opsNotificationFrequency.
  ///
  /// In en, this message translates to:
  /// **'Notification Frequency'**
  String get opsNotificationFrequency;

  /// No description provided for @opsImmediately.
  ///
  /// In en, this message translates to:
  /// **'Immediately'**
  String get opsImmediately;

  /// No description provided for @opsDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get opsDaily;

  /// No description provided for @opsNeverMute.
  ///
  /// In en, this message translates to:
  /// **'Never (Mute)'**
  String get opsNeverMute;

  /// No description provided for @opsSeverityLevel.
  ///
  /// In en, this message translates to:
  /// **'Severity Level'**
  String get opsSeverityLevel;

  /// No description provided for @opsAlertClassPolicyForSaved.
  ///
  /// In en, this message translates to:
  /// **'Alert class policy for \"{p0}\" saved.'**
  String opsAlertClassPolicyForSaved(String p0);

  /// No description provided for @opsLoadingTruenasMailAlertSettings.
  ///
  /// In en, this message translates to:
  /// **'Loading TrueNAS mail & alert settings…'**
  String get opsLoadingTruenasMailAlertSettings;

  /// No description provided for @opsAlertDeliveryPipelineCheck3.
  ///
  /// In en, this message translates to:
  /// **'Alert Delivery Pipeline Check (3 Steps)'**
  String get opsAlertDeliveryPipelineCheck3;

  /// No description provided for @opsOutboundSmtp.
  ///
  /// In en, this message translates to:
  /// **'Outbound SMTP'**
  String get opsOutboundSmtp;

  /// No description provided for @opsAdminRecipient.
  ///
  /// In en, this message translates to:
  /// **'Admin Recipient'**
  String get opsAdminRecipient;

  /// No description provided for @opsAlertChannelsOn.
  ///
  /// In en, this message translates to:
  /// **'Alert Channels ({p0} on)'**
  String opsAlertChannelsOn(String p0);

  /// No description provided for @opsSystemEmailSmtpAdminRecipient.
  ///
  /// In en, this message translates to:
  /// **'System Email (SMTP) & Admin Recipient'**
  String get opsSystemEmailSmtpAdminRecipient;

  /// No description provided for @opsEmailAlertsSetup3In.
  ///
  /// In en, this message translates to:
  /// **'Email Alerts Setup (3-in-1)'**
  String get opsEmailAlertsSetup3In;

  /// No description provided for @opsAlertEmailReady.
  ///
  /// In en, this message translates to:
  /// **'Alert email ready: {p0}'**
  String opsAlertEmailReady(String p0);

  /// No description provided for @opsNotConfiguredPickProviderSet.
  ///
  /// In en, this message translates to:
  /// **'Not configured • Pick provider & set up in 1 minute'**
  String get opsNotConfiguredPickProviderSet;

  /// No description provided for @opsConfigured.
  ///
  /// In en, this message translates to:
  /// **'Configured'**
  String get opsConfigured;

  /// No description provided for @opsSetupNeeded.
  ///
  /// In en, this message translates to:
  /// **'Setup Needed'**
  String get opsSetupNeeded;

  /// No description provided for @opsQuickSmtpProviderPresets.
  ///
  /// In en, this message translates to:
  /// **'Quick SMTP Provider Presets'**
  String get opsQuickSmtpProviderPresets;

  /// No description provided for @opsFromEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'From Email Address'**
  String get opsFromEmailAddress;

  /// No description provided for @opsOutgoingSmtpServer.
  ///
  /// In en, this message translates to:
  /// **'Outgoing SMTP Server'**
  String get opsOutgoingSmtpServer;

  /// No description provided for @opsPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get opsPort;

  /// No description provided for @opsTransportSecurity.
  ///
  /// In en, this message translates to:
  /// **'Transport Security'**
  String get opsTransportSecurity;

  /// No description provided for @opsUseSmtpAuthentication.
  ///
  /// In en, this message translates to:
  /// **'Use SMTP Authentication'**
  String get opsUseSmtpAuthentication;

  /// No description provided for @opsSmtpUsername.
  ///
  /// In en, this message translates to:
  /// **'SMTP Username'**
  String get opsSmtpUsername;

  /// No description provided for @opsSmtpPasswordAppPassword.
  ///
  /// In en, this message translates to:
  /// **'SMTP Password / App Password'**
  String get opsSmtpPasswordAppPassword;

  /// No description provided for @opsEmailAppPasswordAuthCode.
  ///
  /// In en, this message translates to:
  /// **'Email App Password / Auth Code'**
  String get opsEmailAppPasswordAuthCode;

  /// No description provided for @opsSavedLeaveBlankToKeep.
  ///
  /// In en, this message translates to:
  /// **'Saved (leave blank to keep existing)'**
  String get opsSavedLeaveBlankToKeep;

  /// No description provided for @opsFromDisplayNameFromname.
  ///
  /// In en, this message translates to:
  /// **'From Display Name (fromname)'**
  String get opsFromDisplayNameFromname;

  /// No description provided for @opsAdminAlertRecipientEmail.
  ///
  /// In en, this message translates to:
  /// **'Admin Alert Recipient Email'**
  String get opsAdminAlertRecipientEmail;

  /// No description provided for @opsAlsoUpdateCurrentAdminAccount.
  ///
  /// In en, this message translates to:
  /// **'Also update current admin account email so system alerts know where to deliver'**
  String get opsAlsoUpdateCurrentAdminAccount;

  /// No description provided for @opsAutomaticallyCreateEnableAnEmail.
  ///
  /// In en, this message translates to:
  /// **'Automatically create & enable an Email alert channel (WARNING+)'**
  String get opsAutomaticallyCreateEnableAnEmail;

  /// No description provided for @opsPreviewSaveEmail.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save Email'**
  String get opsPreviewSaveEmail;

  /// No description provided for @opsUpsPowerOutageProtection.
  ///
  /// In en, this message translates to:
  /// **'UPS Power Outage Protection'**
  String get opsUpsPowerOutageProtection;

  /// No description provided for @opsUpsActiveSafeAutoShutdown.
  ///
  /// In en, this message translates to:
  /// **'UPS active ({p0}) — safe auto-shutdown armed.'**
  String opsUpsActiveSafeAutoShutdown(String p0);

  /// No description provided for @opsConnectAUsbUpsApc.
  ///
  /// In en, this message translates to:
  /// **'Connect a USB UPS (APC/CyberPower/Eaton) so TrueNAS shuts down safely on outages.'**
  String get opsConnectAUsbUpsApc;

  /// No description provided for @opsConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get opsConfigure;

  /// No description provided for @opsSetUpUps.
  ///
  /// In en, this message translates to:
  /// **'Set Up UPS'**
  String get opsSetUpUps;

  /// No description provided for @opsAlertNotificationChannels.
  ///
  /// In en, this message translates to:
  /// **'Alert Notification Channels'**
  String get opsAlertNotificationChannels;

  /// No description provided for @opsChannelSEnabledEmailTelegram.
  ///
  /// In en, this message translates to:
  /// **'{p0} channel(s), {p1} enabled (Email / Telegram / Slack)'**
  String opsChannelSEnabledEmailTelegram(String p0, String p1);

  /// No description provided for @opsKeepAtLeast1Channel.
  ///
  /// In en, this message translates to:
  /// **'Keep at least 1 channel enabled so drive faults or pool degradation never go unnoticed.'**
  String get opsKeepAtLeast1Channel;

  /// No description provided for @opsAddChannel.
  ///
  /// In en, this message translates to:
  /// **'Add Channel'**
  String get opsAddChannel;

  /// No description provided for @opsNoExternalAlertServicesConfigured.
  ///
  /// In en, this message translates to:
  /// **'No external alert services configured yet.'**
  String get opsNoExternalAlertServicesConfigured;

  /// No description provided for @opsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get opsDisabled;

  /// No description provided for @opsChannelAttributes.
  ///
  /// In en, this message translates to:
  /// **'Channel attributes'**
  String get opsChannelAttributes;

  /// No description provided for @opsTestAlertDeliveredTo.
  ///
  /// In en, this message translates to:
  /// **'Test alert delivered to \"{p0}\"!'**
  String opsTestAlertDeliveredTo(String p0);

  /// No description provided for @opsTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get opsTest;

  /// No description provided for @opsDeletedAlertService.
  ///
  /// In en, this message translates to:
  /// **'Deleted alert service \"{p0}\".'**
  String opsDeletedAlertService(String p0);

  /// No description provided for @opsAdvancedAlertClassRulesMuting.
  ///
  /// In en, this message translates to:
  /// **'Advanced: Alert Class Rules & Muting'**
  String get opsAdvancedAlertClassRulesMuting;

  /// No description provided for @opsUsingTruenasDefaultsForAll.
  ///
  /// In en, this message translates to:
  /// **'Using TrueNAS defaults for all alert classes'**
  String get opsUsingTruenasDefaultsForAll;

  /// No description provided for @opsCustomAlertClassOverrideS.
  ///
  /// In en, this message translates to:
  /// **'{p0} custom alert class override(s)'**
  String opsCustomAlertClassOverrideS(String p0);

  /// No description provided for @opsOverrideSeverityOrDeliveryPolicy.
  ///
  /// In en, this message translates to:
  /// **'Override severity or delivery policy for specific TrueNAS alert classes (e.g. DAILY or NEVER).'**
  String get opsOverrideSeverityOrDeliveryPolicy;

  /// No description provided for @opsAddRule.
  ///
  /// In en, this message translates to:
  /// **'Add Rule'**
  String get opsAddRule;

  /// No description provided for @opsResetToDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get opsResetToDefault;

  /// No description provided for @opsResetToDefaultPolicy.
  ///
  /// In en, this message translates to:
  /// **'Reset \"{p0}\" to default policy.'**
  String opsResetToDefaultPolicy(String p0);

  /// No description provided for @opsInvalidCustomAttributesJson.
  ///
  /// In en, this message translates to:
  /// **'Invalid custom attributes JSON.'**
  String get opsInvalidCustomAttributesJson;

  /// No description provided for @opsPleaseEnterAChannelName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a channel name.'**
  String get opsPleaseEnterAChannelName;

  /// No description provided for @opsAlertChannelSaved.
  ///
  /// In en, this message translates to:
  /// **'Alert channel \"{p0}\" saved.'**
  String opsAlertChannelSaved(String p0);

  /// No description provided for @opsAddAlertNotificationChannel.
  ///
  /// In en, this message translates to:
  /// **'Add Alert Notification Channel'**
  String get opsAddAlertNotificationChannel;

  /// No description provided for @opsEditAlertNotificationChannel.
  ///
  /// In en, this message translates to:
  /// **'Edit Alert Notification Channel'**
  String get opsEditAlertNotificationChannel;

  /// No description provided for @opsChannelName.
  ///
  /// In en, this message translates to:
  /// **'Channel Name'**
  String get opsChannelName;

  /// No description provided for @opsEGHomeTelegramBot.
  ///
  /// In en, this message translates to:
  /// **'e.g. Home Telegram Bot'**
  String get opsEGHomeTelegramBot;

  /// No description provided for @opsServiceType.
  ///
  /// In en, this message translates to:
  /// **'Service Type'**
  String get opsServiceType;

  /// No description provided for @opsMinimumAlertLevel.
  ///
  /// In en, this message translates to:
  /// **'Minimum Alert Level'**
  String get opsMinimumAlertLevel;

  /// No description provided for @opsEnableThisChannel.
  ///
  /// In en, this message translates to:
  /// **'Enable this channel'**
  String get opsEnableThisChannel;

  /// No description provided for @opsOverrideRecipientEmailOptional.
  ///
  /// In en, this message translates to:
  /// **'Override Recipient Email (optional)'**
  String get opsOverrideRecipientEmailOptional;

  /// No description provided for @opsTelegramBotToken.
  ///
  /// In en, this message translates to:
  /// **'Telegram Bot Token'**
  String get opsTelegramBotToken;

  /// No description provided for @opsChatIdsCommaSeparated.
  ///
  /// In en, this message translates to:
  /// **'Chat IDs (comma-separated)'**
  String get opsChatIdsCommaSeparated;

  /// No description provided for @opsServiceAttributesJson.
  ///
  /// In en, this message translates to:
  /// **'Service Attributes (JSON)'**
  String get opsServiceAttributesJson;

  /// No description provided for @opsViewRpc.
  ///
  /// In en, this message translates to:
  /// **'View RPC'**
  String get opsViewRpc;

  /// No description provided for @opsOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed: {p0}'**
  String opsOperationFailed(String p0);

  /// No description provided for @opsScrubScheduleForSaved.
  ///
  /// In en, this message translates to:
  /// **'Scrub schedule for \"{p0}\" saved.'**
  String opsScrubScheduleForSaved(String p0);

  /// No description provided for @opsRemovedScrubScheduleFor.
  ///
  /// In en, this message translates to:
  /// **'Removed scrub schedule for \"{p0}\".'**
  String opsRemovedScrubScheduleFor(String p0);

  /// No description provided for @opsPoolMaintenance.
  ///
  /// In en, this message translates to:
  /// **'Pool Maintenance: {p0}'**
  String opsPoolMaintenance(String p0);

  /// No description provided for @opsScheduledScrubChecksSsdAuto.
  ///
  /// In en, this message translates to:
  /// **'Scheduled Scrub checks, SSD Auto-TRIM & pool lifecycle'**
  String get opsScheduledScrubChecksSsdAuto;

  /// No description provided for @opsScheduledIntegrityCheckZfsScrub.
  ///
  /// In en, this message translates to:
  /// **'Scheduled Integrity Check (ZFS Scrub)'**
  String get opsScheduledIntegrityCheckZfsScrub;

  /// No description provided for @opsNoScheduleConfiguredYet.
  ///
  /// In en, this message translates to:
  /// **'No schedule configured yet'**
  String get opsNoScheduleConfiguredYet;

  /// No description provided for @opsScrubNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get opsScrubNotConfigured;

  /// No description provided for @opsEnableScheduledScrub.
  ///
  /// In en, this message translates to:
  /// **'Enable Scheduled Scrub'**
  String get opsEnableScheduledScrub;

  /// No description provided for @opsAutomaticallyVerifiesChecksumsAndRepairs.
  ///
  /// In en, this message translates to:
  /// **'Automatically verifies checksums and repairs silent bit-rot using ZFS redundancy.'**
  String get opsAutomaticallyVerifiesChecksumsAndRepairs;

  /// No description provided for @opsMonthly1st0300Rec.
  ///
  /// In en, this message translates to:
  /// **'Monthly 1st 03:00 (Rec.)'**
  String get opsMonthly1st0300Rec;

  /// No description provided for @opsBiWeeklySun0300.
  ///
  /// In en, this message translates to:
  /// **'Bi-weekly Sun 03:00'**
  String get opsBiWeeklySun0300;

  /// No description provided for @opsWeeklySun0300.
  ///
  /// In en, this message translates to:
  /// **'Weekly Sun 03:00'**
  String get opsWeeklySun0300;

  /// No description provided for @opsCustomCron.
  ///
  /// In en, this message translates to:
  /// **'Custom Cron'**
  String get opsCustomCron;

  /// No description provided for @opsThresholdDays.
  ///
  /// In en, this message translates to:
  /// **'Threshold Days'**
  String get opsThresholdDays;

  /// No description provided for @opsHour.
  ///
  /// In en, this message translates to:
  /// **'Hour'**
  String get opsHour;

  /// No description provided for @opsCreateScrubSchedule.
  ///
  /// In en, this message translates to:
  /// **'Create Scrub Schedule'**
  String get opsCreateScrubSchedule;

  /// No description provided for @opsSaveScrubSchedule.
  ///
  /// In en, this message translates to:
  /// **'Save Scrub Schedule'**
  String get opsSaveScrubSchedule;

  /// No description provided for @opsDeleteSchedule.
  ///
  /// In en, this message translates to:
  /// **'Delete Schedule'**
  String get opsDeleteSchedule;

  /// No description provided for @opsSsdAutoTrimZfsAutotrim.
  ///
  /// In en, this message translates to:
  /// **'SSD Auto-TRIM (ZFS autotrim)'**
  String get opsSsdAutoTrimZfsAutotrim;

  /// No description provided for @opsEnabledOnReclaimsFreedSsd.
  ///
  /// In en, this message translates to:
  /// **'Enabled (ON) • Reclaims freed SSD blocks'**
  String get opsEnabledOnReclaimsFreedSsd;

  /// No description provided for @opsDisabledOff.
  ///
  /// In en, this message translates to:
  /// **'Disabled (OFF)'**
  String get opsDisabledOff;

  /// No description provided for @opsAllSsdNvmePoolDetected.
  ///
  /// In en, this message translates to:
  /// **'All-SSD/NVMe pool detected ({p0} drive(s)). Enabling Auto-TRIM is recommended for sustained write speed & wear leveling.'**
  String opsAllSsdNvmePoolDetected(String p0);

  /// No description provided for @opsAllHddPoolDetectedDrive.
  ///
  /// In en, this message translates to:
  /// **'All-HDD pool detected ({p0} drive(s)). Spinning HDDs do not benefit from TRIM; keep OFF.'**
  String opsAllHddPoolDetectedDrive(String p0);

  /// No description provided for @opsManagesSsdTrimNativelyVia.
  ///
  /// In en, this message translates to:
  /// **'Manages SSD TRIM natively via the ZFS pool autotrim property.'**
  String get opsManagesSsdTrimNativelyVia;

  /// No description provided for @opsEnablePoolAutoTrimAutotrim.
  ///
  /// In en, this message translates to:
  /// **'Enable Pool Auto-TRIM (autotrim=ON)'**
  String get opsEnablePoolAutoTrimAutotrim;

  /// No description provided for @opsRecommendedCarePackAppliedAuto.
  ///
  /// In en, this message translates to:
  /// **'Recommended Care Pack applied! Auto-maintenance is now active.'**
  String get opsRecommendedCarePackAppliedAuto;

  /// No description provided for @opsOneClickRecommendedCarePack.
  ///
  /// In en, this message translates to:
  /// **'One-Click Recommended Care Pack'**
  String get opsOneClickRecommendedCarePack;

  /// No description provided for @opsApply4SetAndForget.
  ///
  /// In en, this message translates to:
  /// **'Apply 4 set-and-forget maintenance & security baselines in one previewed batch'**
  String get opsApply4SetAndForget;

  /// No description provided for @opsClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get opsClose;

  /// No description provided for @opsPreviewApply.
  ///
  /// In en, this message translates to:
  /// **'Preview & Apply ({p0})'**
  String opsPreviewApply(String p0);

  /// No description provided for @opsAll4CoreMaintenanceSafeguards.
  ///
  /// In en, this message translates to:
  /// **'All 4 core maintenance safeguards are already active!'**
  String get opsAll4CoreMaintenanceSafeguards;

  /// No description provided for @opsRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get opsRecommended;

  /// No description provided for @opsNew2faTotpSecretIssued.
  ///
  /// In en, this message translates to:
  /// **'New 2FA TOTP secret issued! Scan the QR code and verify a 6-digit code.'**
  String get opsNew2faTotpSecretIssued;

  /// No description provided for @ops6DigitCodeDidNot.
  ///
  /// In en, this message translates to:
  /// **'6-digit code did not match. Ensure phone and NAS clocks (NTP) are synced and retry.'**
  String get ops6DigitCodeDidNot;

  /// No description provided for @opsGlobalTruenas2faIsNow.
  ///
  /// In en, this message translates to:
  /// **'Global TrueNAS 2FA is now ENABLED!'**
  String get opsGlobalTruenas2faIsNow;

  /// No description provided for @opsGlobalTruenas2faDisabled.
  ///
  /// In en, this message translates to:
  /// **'Global TrueNAS 2FA disabled.'**
  String get opsGlobalTruenas2faDisabled;

  /// No description provided for @opsCleared2faSecretFor.
  ///
  /// In en, this message translates to:
  /// **'Cleared 2FA secret for \"{p0}\".'**
  String opsCleared2faSecretFor(String p0);

  /// No description provided for @opsLoadingTwoFactorAuthenticationStatus.
  ///
  /// In en, this message translates to:
  /// **'Loading Two-Factor Authentication status…'**
  String get opsLoadingTwoFactorAuthenticationStatus;

  /// No description provided for @opsAdministratorTwoFactorAuth2fa.
  ///
  /// In en, this message translates to:
  /// **'Administrator Two-Factor Auth (2FA / TOTP)'**
  String get opsAdministratorTwoFactorAuth2fa;

  /// No description provided for @opsGlobal2faIsActivePassword.
  ///
  /// In en, this message translates to:
  /// **'Global 2FA is ACTIVE: password logins require a 6-digit TOTP code (API keys continue working).'**
  String get opsGlobal2faIsActivePassword;

  /// No description provided for @opsGlobal2faIsCurrentlyOff.
  ///
  /// In en, this message translates to:
  /// **'Global 2FA is currently OFF. Follow the 3-step anti-lockout guide below to enable it safely.'**
  String get opsGlobal2faIsCurrentlyOff;

  /// No description provided for @opsDisableGlobal2fa.
  ///
  /// In en, this message translates to:
  /// **'Disable Global 2FA'**
  String get opsDisableGlobal2fa;

  /// No description provided for @opsAntiLockout2faSetupWizard.
  ///
  /// In en, this message translates to:
  /// **'Anti-Lockout 2FA Setup Wizard'**
  String get opsAntiLockout2faSetupWizard;

  /// No description provided for @ops6DigitCodeVerifiedReady.
  ///
  /// In en, this message translates to:
  /// **'6-digit code verified • Ready to enable'**
  String get ops6DigitCodeVerifiedReady;

  /// No description provided for @opsScanQrVerify6Digit.
  ///
  /// In en, this message translates to:
  /// **'Scan QR & verify 6-digit code'**
  String get opsScanQrVerify6Digit;

  /// No description provided for @opsWorksWithGoogleApplePasswords.
  ///
  /// In en, this message translates to:
  /// **'Works with Google, Apple Passwords, 1Password, Bitwarden'**
  String get opsWorksWithGoogleApplePasswords;

  /// No description provided for @opsStep1GeneratePersonalTotp.
  ///
  /// In en, this message translates to:
  /// **'Step 1: Generate Personal TOTP Secret for \"{p0}\"'**
  String opsStep1GeneratePersonalTotp(String p0);

  /// No description provided for @opsRotateRegenerateQrSecret.
  ///
  /// In en, this message translates to:
  /// **'Rotate / Regenerate QR Secret'**
  String get opsRotateRegenerateQrSecret;

  /// No description provided for @opsGenerateMy2faQrCode.
  ///
  /// In en, this message translates to:
  /// **'Generate My 2FA QR Code'**
  String get opsGenerateMy2faQrCode;

  /// No description provided for @opsClearPersonalSecret.
  ///
  /// In en, this message translates to:
  /// **'Clear Personal Secret'**
  String get opsClearPersonalSecret;

  /// No description provided for @opsScanThisLocallyGeneratedQr.
  ///
  /// In en, this message translates to:
  /// **'Scan this locally generated QR code with your authenticator app'**
  String get opsScanThisLocallyGeneratedQr;

  /// No description provided for @opsRevealSetupKey.
  ///
  /// In en, this message translates to:
  /// **'Reveal Setup Key'**
  String get opsRevealSetupKey;

  /// No description provided for @opsCopiedBase32SetupKey.
  ///
  /// In en, this message translates to:
  /// **'Copied Base32 setup key'**
  String get opsCopiedBase32SetupKey;

  /// No description provided for @opsCopyKey.
  ///
  /// In en, this message translates to:
  /// **'Copy Key'**
  String get opsCopyKey;

  /// No description provided for @opsStep2Verify6Digit.
  ///
  /// In en, this message translates to:
  /// **'Step 2: Verify 6-Digit Code (Anti-Lockout Guard)'**
  String get opsStep2Verify6Digit;

  /// No description provided for @ops6DigitTotpCode.
  ///
  /// In en, this message translates to:
  /// **'6-Digit TOTP Code'**
  String get ops6DigitTotpCode;

  /// No description provided for @opsVerifyCode.
  ///
  /// In en, this message translates to:
  /// **'Verify Code'**
  String get opsVerifyCode;

  /// No description provided for @opsCodeVerifiedYourAuthenticatorIs.
  ///
  /// In en, this message translates to:
  /// **'Code verified! Your authenticator is in sync — safe to enable global 2FA.'**
  String get opsCodeVerifiedYourAuthenticatorIs;

  /// No description provided for @opsStep3ActivateGlobalTruenas.
  ///
  /// In en, this message translates to:
  /// **'Step 3: Activate Global TrueNAS 2FA'**
  String get opsStep3ActivateGlobalTruenas;

  /// No description provided for @opsClockToleranceWindowRecommended1.
  ///
  /// In en, this message translates to:
  /// **'Clock Tolerance Window (Recommended: 1)'**
  String get opsClockToleranceWindowRecommended1;

  /// No description provided for @opsAlsoRequire2faForSsh.
  ///
  /// In en, this message translates to:
  /// **'Also require 2FA for SSH logins'**
  String get opsAlsoRequire2faForSsh;

  /// No description provided for @opsCompleteStep2CodeVerification.
  ///
  /// In en, this message translates to:
  /// **'Complete Step 2 code verification before enabling global 2FA (anti-lockout protection).'**
  String get opsCompleteStep2CodeVerification;

  /// No description provided for @opsGenerateAndVerifyAPersonal.
  ///
  /// In en, this message translates to:
  /// **'Generate and verify a personal 2FA QR secret in Step 1 first.'**
  String get opsGenerateAndVerifyAPersonal;

  /// No description provided for @opsSave2faSettings.
  ///
  /// In en, this message translates to:
  /// **'Save 2FA Settings'**
  String get opsSave2faSettings;

  /// No description provided for @opsPreviewEnableGlobal2fa.
  ///
  /// In en, this message translates to:
  /// **'Preview & Enable Global 2FA'**
  String get opsPreviewEnableGlobal2fa;

  /// No description provided for @opsSystemBasics.
  ///
  /// In en, this message translates to:
  /// **'System Basics'**
  String get opsSystemBasics;

  /// No description provided for @opsForceHttpsOn.
  ///
  /// In en, this message translates to:
  /// **'Force HTTPS ON'**
  String get opsForceHttpsOn;

  /// No description provided for @opsHttpAllowed.
  ///
  /// In en, this message translates to:
  /// **'HTTP Allowed'**
  String get opsHttpAllowed;

  /// No description provided for @opsHostRebootAndSafeShutdown.
  ///
  /// In en, this message translates to:
  /// **'Host reboot and safe shutdown are consolidated in the top Server Switcher menu (and General & API in Pro Mode).'**
  String get opsHostRebootAndSafeShutdown;

  /// No description provided for @opsPleaseChooseAValidUps.
  ///
  /// In en, this message translates to:
  /// **'Please choose a valid UPS driver from the list.'**
  String get opsPleaseChooseAValidUps;

  /// No description provided for @opsUpsPowerProtectionSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'UPS power protection settings saved!'**
  String get opsUpsPowerProtectionSettingsSaved;

  /// No description provided for @opsUpsPowerProtectionSettings.
  ///
  /// In en, this message translates to:
  /// **'UPS Power Protection Settings'**
  String get opsUpsPowerProtectionSettings;

  /// No description provided for @opsLocalUsbMaster.
  ///
  /// In en, this message translates to:
  /// **'Local USB (Master)'**
  String get opsLocalUsbMaster;

  /// No description provided for @opsRemoteNutSlave.
  ///
  /// In en, this message translates to:
  /// **'Remote NUT (Slave)'**
  String get opsRemoteNutSlave;

  /// No description provided for @opsCommonBrandQuickFilter.
  ///
  /// In en, this message translates to:
  /// **'Common Brand Quick Filter'**
  String get opsCommonBrandQuickFilter;

  /// No description provided for @opsSantakNutdrvQx.
  ///
  /// In en, this message translates to:
  /// **'Santak (nutdrv_qx)'**
  String get opsSantakNutdrvQx;

  /// No description provided for @opsSearchUpsDriver.
  ///
  /// In en, this message translates to:
  /// **'Search UPS Driver'**
  String get opsSearchUpsDriver;

  /// No description provided for @opsUpsDriver.
  ///
  /// In en, this message translates to:
  /// **'UPS Driver'**
  String get opsUpsDriver;

  /// No description provided for @opsPortHostnameAutoForUsb.
  ///
  /// In en, this message translates to:
  /// **'Port / Hostname (auto for USB)'**
  String get opsPortHostnameAutoForUsb;

  /// No description provided for @opsRemoteNutServerHostIp.
  ///
  /// In en, this message translates to:
  /// **'Remote NUT Server Host / IP'**
  String get opsRemoteNutServerHostIp;

  /// No description provided for @opsRemotePort.
  ///
  /// In en, this message translates to:
  /// **'Remote Port'**
  String get opsRemotePort;

  /// No description provided for @opsPowerOutageShutdownMode.
  ///
  /// In en, this message translates to:
  /// **'Power Outage Shutdown Mode'**
  String get opsPowerOutageShutdownMode;

  /// No description provided for @opsOnLowBatteryLowbatt.
  ///
  /// In en, this message translates to:
  /// **'On Low Battery (LOWBATT)'**
  String get opsOnLowBatteryLowbatt;

  /// No description provided for @opsAfterNSecondsOnBattery.
  ///
  /// In en, this message translates to:
  /// **'After N Seconds on Battery (BATT)'**
  String get opsAfterNSecondsOnBattery;

  /// No description provided for @opsShutdownTimerSeconds.
  ///
  /// In en, this message translates to:
  /// **'Shutdown Timer (seconds)'**
  String get opsShutdownTimerSeconds;

  /// No description provided for @opsIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Identifier'**
  String get opsIdentifier;

  /// No description provided for @opsMonitorUser.
  ///
  /// In en, this message translates to:
  /// **'Monitor User'**
  String get opsMonitorUser;

  /// No description provided for @opsMonitorPasswordBlankToKeep.
  ///
  /// In en, this message translates to:
  /// **'Monitor Password (blank to keep)'**
  String get opsMonitorPasswordBlankToKeep;

  /// No description provided for @opsPowerOffUpsAfterShutdown.
  ///
  /// In en, this message translates to:
  /// **'Power Off UPS After Shutdown'**
  String get opsPowerOffUpsAfterShutdown;

  /// No description provided for @opsEnableAtBootAndStart.
  ///
  /// In en, this message translates to:
  /// **'Enable at boot and start UPS service after saving'**
  String get opsEnableAtBootAndStart;

  /// No description provided for @opsPreviewSaveUps.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save UPS'**
  String get opsPreviewSaveUps;

  /// No description provided for @opsSshSecuritySettingsUpdated.
  ///
  /// In en, this message translates to:
  /// **'SSH security settings updated.'**
  String get opsSshSecuritySettingsUpdated;

  /// No description provided for @opsSshServiceHardening.
  ///
  /// In en, this message translates to:
  /// **'SSH Service Hardening'**
  String get opsSshServiceHardening;

  /// No description provided for @opsSshTcpPort.
  ///
  /// In en, this message translates to:
  /// **'SSH TCP Port'**
  String get opsSshTcpPort;

  /// No description provided for @opsAllowPasswordAuthentication.
  ///
  /// In en, this message translates to:
  /// **'Allow Password Authentication'**
  String get opsAllowPasswordAuthentication;

  /// No description provided for @opsDisableForKeyOnlySsh.
  ///
  /// In en, this message translates to:
  /// **'Disable for key-only SSH login to block brute-force attacks.'**
  String get opsDisableForKeyOnlySsh;

  /// No description provided for @opsAntiLockoutGuardNoSsh.
  ///
  /// In en, this message translates to:
  /// **'Anti-Lockout Guard: No SSH Public Key Detected'**
  String get opsAntiLockoutGuardNoSsh;

  /// No description provided for @opsAccountHasNoSshPublic.
  ///
  /// In en, this message translates to:
  /// **'Account \"{p0}\" has no SSH public key. Disabling password login right now will lock out SSH access.'**
  String opsAccountHasNoSshPublic(String p0);

  /// No description provided for @opsIUnderstandTheLockoutRisk.
  ///
  /// In en, this message translates to:
  /// **'I understand the lockout risk and still want to disable SSH password auth'**
  String get opsIUnderstandTheLockoutRisk;

  /// No description provided for @opsSshAccessIsGovernedPer.
  ///
  /// In en, this message translates to:
  /// **'SSH access is governed per user and through password_login_groups.'**
  String get opsSshAccessIsGovernedPer;

  /// No description provided for @opsAllowTcpPortForwarding.
  ///
  /// In en, this message translates to:
  /// **'Allow TCP Port Forwarding'**
  String get opsAllowTcpPortForwarding;

  /// No description provided for @opsPreviewSaveSsh.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save SSH'**
  String get opsPreviewSaveSsh;

  /// No description provided for @opsGlobalSmbSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Global SMB settings saved.'**
  String get opsGlobalSmbSettingsSaved;

  /// No description provided for @opsGlobalSmbSettings.
  ///
  /// In en, this message translates to:
  /// **'Global SMB Settings'**
  String get opsGlobalSmbSettings;

  /// No description provided for @opsNetbiosName.
  ///
  /// In en, this message translates to:
  /// **'NetBIOS Name'**
  String get opsNetbiosName;

  /// No description provided for @opsWorkgroup.
  ///
  /// In en, this message translates to:
  /// **'Workgroup'**
  String get opsWorkgroup;

  /// No description provided for @opsEnableAppleSmb23Extensions.
  ///
  /// In en, this message translates to:
  /// **'Enable Apple SMB2/3 Extensions'**
  String get opsEnableAppleSmb23Extensions;

  /// No description provided for @opsEnableSmbMultichannel.
  ///
  /// In en, this message translates to:
  /// **'Enable SMB Multichannel'**
  String get opsEnableSmbMultichannel;

  /// No description provided for @opsAggregatesMultipleNicPathsFor.
  ///
  /// In en, this message translates to:
  /// **'Aggregates multiple NIC paths for higher SMB throughput.'**
  String get opsAggregatesMultipleNicPathsFor;

  /// No description provided for @opsMinimumSmbProtocol.
  ///
  /// In en, this message translates to:
  /// **'Minimum SMB Protocol'**
  String get opsMinimumSmbProtocol;

  /// No description provided for @opsSmb2IsRecommendedSmb1Is.
  ///
  /// In en, this message translates to:
  /// **'SMB2 is recommended; SMB1 is insecure and SMB3 may block legacy devices.'**
  String get opsSmb2IsRecommendedSmb1Is;

  /// No description provided for @opsSmb2Recommended.
  ///
  /// In en, this message translates to:
  /// **'SMB2 (Recommended)'**
  String get opsSmb2Recommended;

  /// No description provided for @opsSmb3ModernClientsOnly.
  ///
  /// In en, this message translates to:
  /// **'SMB3 (Modern clients only)'**
  String get opsSmb3ModernClientsOnly;

  /// No description provided for @opsSmb1LegacyUnsafe.
  ///
  /// In en, this message translates to:
  /// **'SMB1 (Legacy · Unsafe)'**
  String get opsSmb1LegacyUnsafe;

  /// No description provided for @opsEnableLegacySmb1SupportUnsafe.
  ///
  /// In en, this message translates to:
  /// **'Enable Legacy SMB1 Support (Unsafe)'**
  String get opsEnableLegacySmb1SupportUnsafe;

  /// No description provided for @opsPreviewSaveSmb.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save SMB'**
  String get opsPreviewSaveSmb;

  /// No description provided for @opsGlobalNfsSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Global NFS settings saved.'**
  String get opsGlobalNfsSettingsSaved;

  /// No description provided for @opsGlobalNfsSettings.
  ///
  /// In en, this message translates to:
  /// **'Global NFS Settings'**
  String get opsGlobalNfsSettings;

  /// No description provided for @opsEnableNfsv4Protocol.
  ///
  /// In en, this message translates to:
  /// **'Enable NFSv4 Protocol'**
  String get opsEnableNfsv4Protocol;

  /// No description provided for @opsAllowNonRootMount.
  ///
  /// In en, this message translates to:
  /// **'Allow Non-Root Mount'**
  String get opsAllowNonRootMount;

  /// No description provided for @opsHelpfulForMacosAndCertain.
  ///
  /// In en, this message translates to:
  /// **'Helpful for macOS and certain media players.'**
  String get opsHelpfulForMacosAndCertain;

  /// No description provided for @opsRequireKerberosForNfsv4.
  ///
  /// In en, this message translates to:
  /// **'Require Kerberos for NFSv4'**
  String get opsRequireKerberosForNfsv4;

  /// No description provided for @opsPreviewSaveNfs.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save NFS'**
  String get opsPreviewSaveNfs;

  /// No description provided for @opsAValidTruenasTlsCertificate.
  ///
  /// In en, this message translates to:
  /// **'A valid TrueNAS TLS certificate must be selected when FTPS/TLS is enabled.'**
  String get opsAValidTruenasTlsCertificate;

  /// No description provided for @opsFtpSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'FTP settings saved.'**
  String get opsFtpSettingsSaved;

  /// No description provided for @opsFtpServiceSettings.
  ///
  /// In en, this message translates to:
  /// **'FTP Service Settings'**
  String get opsFtpServiceSettings;

  /// No description provided for @opsMaxClients.
  ///
  /// In en, this message translates to:
  /// **'Max Clients'**
  String get opsMaxClients;

  /// No description provided for @opsAllowLocalUsersOnlyNo.
  ///
  /// In en, this message translates to:
  /// **'Allow Local Users Only (No Anonymous)'**
  String get opsAllowLocalUsersOnlyNo;

  /// No description provided for @opsEnableFtpsTlsEncryption.
  ///
  /// In en, this message translates to:
  /// **'Enable FTPS (TLS Encryption)'**
  String get opsEnableFtpsTlsEncryption;

  /// No description provided for @opsTlsCertificateForFtps.
  ///
  /// In en, this message translates to:
  /// **'TLS Certificate for FTPS'**
  String get opsTlsCertificateForFtps;

  /// No description provided for @opsNoTlsCertificatesFoundCreate.
  ///
  /// In en, this message translates to:
  /// **'No TLS certificates found. Create or import a certificate under System → Security before enabling FTPS.'**
  String get opsNoTlsCertificatesFoundCreate;

  /// No description provided for @opsPreviewSaveFtp.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save FTP'**
  String get opsPreviewSaveFtp;

  /// No description provided for @opsNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get opsNotConfigured;

  /// No description provided for @opsServiceRestarted.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" restarted.'**
  String opsServiceRestarted(String p0);

  /// No description provided for @opsAutostart.
  ///
  /// In en, this message translates to:
  /// **'Autostart'**
  String get opsAutostart;

  /// No description provided for @opsManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get opsManual;

  /// No description provided for @opsStopService.
  ///
  /// In en, this message translates to:
  /// **'Stop service'**
  String get opsStopService;

  /// No description provided for @opsStartService.
  ///
  /// In en, this message translates to:
  /// **'Start service'**
  String get opsStartService;

  /// No description provided for @opsAutostartOnTapToTurn.
  ///
  /// In en, this message translates to:
  /// **'Autostart ON (tap to turn off)'**
  String get opsAutostartOnTapToTurn;

  /// No description provided for @opsAutostartOffTapToTurn.
  ///
  /// In en, this message translates to:
  /// **'Autostart OFF (tap to turn on)'**
  String get opsAutostartOffTapToTurn;

  /// No description provided for @opsRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get opsRestart;

  /// No description provided for @opsStartAutomaticallyAtBoot.
  ///
  /// In en, this message translates to:
  /// **'Start Automatically at Boot'**
  String get opsStartAutomaticallyAtBoot;

  /// No description provided for @opsConfigureInWebui.
  ///
  /// In en, this message translates to:
  /// **'Configure in WebUI'**
  String get opsConfigureInWebui;

  /// No description provided for @opsLoadingTruenasSystemServices.
  ///
  /// In en, this message translates to:
  /// **'Loading TrueNAS system services…'**
  String get opsLoadingTruenasSystemServices;

  /// No description provided for @opsTruenasSystemServices.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS System Services'**
  String get opsTruenasSystemServices;

  /// No description provided for @opsRunningAutostart.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} running • {p2} autostart'**
  String opsRunningAutostart(String p0, String p1, String p2);

  /// No description provided for @opsMoreBackgroundServices.
  ///
  /// In en, this message translates to:
  /// **'More Background Services'**
  String get opsMoreBackgroundServices;

  /// No description provided for @opsAuxiliarySystemDaemonS.
  ///
  /// In en, this message translates to:
  /// **'{p0} auxiliary system daemon(s)'**
  String opsAuxiliarySystemDaemonS(String p0);

  /// No description provided for @opsSystemGeneralSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'System general settings saved!'**
  String get opsSystemGeneralSettingsSaved;

  /// No description provided for @opsAddNtpTimeServer.
  ///
  /// In en, this message translates to:
  /// **'Add NTP Time Server'**
  String get opsAddNtpTimeServer;

  /// No description provided for @opsNtpServerHostnameIp.
  ///
  /// In en, this message translates to:
  /// **'NTP Server Hostname / IP'**
  String get opsNtpServerHostnameIp;

  /// No description provided for @opsPreferThisServer.
  ///
  /// In en, this message translates to:
  /// **'Prefer this server'**
  String get opsPreferThisServer;

  /// No description provided for @opsEnableIburst.
  ///
  /// In en, this message translates to:
  /// **'Enable iBurst'**
  String get opsEnableIburst;

  /// No description provided for @opsPreviewAdd.
  ///
  /// In en, this message translates to:
  /// **'Preview & Add'**
  String get opsPreviewAdd;

  /// No description provided for @opsAddedNtpServer.
  ///
  /// In en, this message translates to:
  /// **'Added NTP server \"{p0}\".'**
  String opsAddedNtpServer(String p0);

  /// No description provided for @opsCreateTruenasApiKey.
  ///
  /// In en, this message translates to:
  /// **'Create TrueNAS API Key'**
  String get opsCreateTruenasApiKey;

  /// No description provided for @opsApiKeyName.
  ///
  /// In en, this message translates to:
  /// **'API Key Name'**
  String get opsApiKeyName;

  /// No description provided for @opsEGHomepageDashboardBackup.
  ///
  /// In en, this message translates to:
  /// **'e.g. Homepage Dashboard / Backup Script'**
  String get opsEGHomepageDashboardBackup;

  /// No description provided for @opsPreviewIssue.
  ///
  /// In en, this message translates to:
  /// **'Preview & Issue'**
  String get opsPreviewIssue;

  /// No description provided for @opsIssuedApiKey.
  ///
  /// In en, this message translates to:
  /// **'Issued API Key \"{p0}\"!'**
  String opsIssuedApiKey(String p0);

  /// No description provided for @opsCopyYourNewApiKey.
  ///
  /// In en, this message translates to:
  /// **'Copy Your New API Key Now'**
  String get opsCopyYourNewApiKey;

  /// No description provided for @opsForSecurityThisSecretKey.
  ///
  /// In en, this message translates to:
  /// **'For security, this secret key is shown ONLY ONCE and cannot be retrieved again:'**
  String get opsForSecurityThisSecretKey;

  /// No description provided for @opsCopiedApiKey.
  ///
  /// In en, this message translates to:
  /// **'Copied API Key'**
  String get opsCopiedApiKey;

  /// No description provided for @opsDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get opsDone;

  /// No description provided for @opsLoadingGeneralSettingsNtpApi.
  ///
  /// In en, this message translates to:
  /// **'Loading general settings, NTP & API keys…'**
  String get opsLoadingGeneralSettingsNtpApi;

  /// No description provided for @opsTruenasSystemGeneralHttps.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS System General & HTTPS'**
  String get opsTruenasSystemGeneralHttps;

  /// No description provided for @opsHttpsForced.
  ///
  /// In en, this message translates to:
  /// **'HTTPS Forced'**
  String get opsHttpsForced;

  /// No description provided for @opsSystemTimezone.
  ///
  /// In en, this message translates to:
  /// **'System Timezone'**
  String get opsSystemTimezone;

  /// No description provided for @opsForceWebuiHttpHttpsRedirect.
  ///
  /// In en, this message translates to:
  /// **'Force WebUI HTTP -> HTTPS Redirect (Recommended)'**
  String get opsForceWebuiHttpHttpsRedirect;

  /// No description provided for @opsPreventsAccidentalPlaintextHttpCredential.
  ///
  /// In en, this message translates to:
  /// **'Prevents accidental plaintext HTTP credential exposure on your LAN.'**
  String get opsPreventsAccidentalPlaintextHttpCredential;

  /// No description provided for @opsPreviewSaveGeneral.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save General'**
  String get opsPreviewSaveGeneral;

  /// No description provided for @opsNtpTimeSynchronizationServers.
  ///
  /// In en, this message translates to:
  /// **'NTP Time Synchronization Servers'**
  String get opsNtpTimeSynchronizationServers;

  /// No description provided for @opsNtpServerSConfiguredKeeps.
  ///
  /// In en, this message translates to:
  /// **'{p0} NTP server(s) configured (keeps 2FA & TLS clocks synced)'**
  String opsNtpServerSConfiguredKeeps(String p0);

  /// No description provided for @opsClockDrift30sBreaks2fa.
  ///
  /// In en, this message translates to:
  /// **'Clock drift >30s breaks 2FA TOTP codes; keep at least 2 reliable NTP peers.'**
  String get opsClockDrift30sBreaks2fa;

  /// No description provided for @opsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get opsAdd;

  /// No description provided for @opsRemovedNtpServer.
  ///
  /// In en, this message translates to:
  /// **'Removed NTP server \"{p0}\".'**
  String opsRemovedNtpServer(String p0);

  /// No description provided for @opsApiKeysManager.
  ///
  /// In en, this message translates to:
  /// **'API Keys Manager'**
  String get opsApiKeysManager;

  /// No description provided for @opsIssuedKeySRevokeUnused.
  ///
  /// In en, this message translates to:
  /// **'{p0} issued key(s) • Revoke unused device keys safely'**
  String opsIssuedKeySRevokeUnused(String p0);

  /// No description provided for @opsCleanUpOldDeviceKeys.
  ///
  /// In en, this message translates to:
  /// **'Clean up old device keys or mint dedicated keys for integrations like Homepage.'**
  String get opsCleanUpOldDeviceKeys;

  /// No description provided for @opsNewKey.
  ///
  /// In en, this message translates to:
  /// **'New Key'**
  String get opsNewKey;

  /// No description provided for @opsNoApiKeysIssuedYet.
  ///
  /// In en, this message translates to:
  /// **'No API keys issued yet.'**
  String get opsNoApiKeysIssuedYet;

  /// No description provided for @opsCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get opsCurrent;

  /// No description provided for @opsActiveSessionKeyCannotBe.
  ///
  /// In en, this message translates to:
  /// **'Active session key cannot be revoked here'**
  String get opsActiveSessionKeyCannotBe;

  /// No description provided for @opsRevokeKey.
  ///
  /// In en, this message translates to:
  /// **'Revoke key'**
  String get opsRevokeKey;

  /// No description provided for @opsRevokedApiKey.
  ///
  /// In en, this message translates to:
  /// **'Revoked API key \"{p0}\".'**
  String opsRevokedApiKey(String p0);

  /// No description provided for @opsNasHostPowerControl.
  ///
  /// In en, this message translates to:
  /// **'NAS Host Power Control'**
  String get opsNasHostPowerControl;

  /// No description provided for @opsGracefullyFlushZfsCachesAnd.
  ///
  /// In en, this message translates to:
  /// **'Gracefully flush ZFS caches and reboot or shut down TrueNAS (requires hostname confirmation).'**
  String get opsGracefullyFlushZfsCachesAnd;

  /// No description provided for @opsAuditVault.
  ///
  /// In en, this message translates to:
  /// **'Audit & Vault'**
  String get opsAuditVault;

  /// No description provided for @opsAuditBackup.
  ///
  /// In en, this message translates to:
  /// **'Audit & Backup'**
  String get opsAuditBackup;

  /// No description provided for @opsNetworkIp.
  ///
  /// In en, this message translates to:
  /// **'Network & IP'**
  String get opsNetworkIp;

  /// No description provided for @opsGeneralApi.
  ///
  /// In en, this message translates to:
  /// **'General & API'**
  String get opsGeneralApi;

  /// No description provided for @opsAlertsUps.
  ///
  /// In en, this message translates to:
  /// **'Alerts & UPS'**
  String get opsAlertsUps;

  /// No description provided for @opsAuditConfigBackup.
  ///
  /// In en, this message translates to:
  /// **'Audit & Config Backup'**
  String get opsAuditConfigBackup;

  /// No description provided for @opsSecurityBasics.
  ///
  /// In en, this message translates to:
  /// **'Security & Basics'**
  String get opsSecurityBasics;

  /// No description provided for @opsSwitchedWebuiCertificateTo.
  ///
  /// In en, this message translates to:
  /// **'Switched WebUI certificate to \"{p0}\"'**
  String opsSwitchedWebuiCertificateTo(String p0);

  /// No description provided for @opsDeletedUnusedCertificate.
  ///
  /// In en, this message translates to:
  /// **'Deleted unused certificate \"{p0}\"'**
  String opsDeletedUnusedCertificate(String p0);

  /// No description provided for @opsDeletedAcmeDnsAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Deleted ACME DNS authenticator \"{p0}\"'**
  String opsDeletedAcmeDnsAuthenticator(String p0);

  /// No description provided for @opsTlsCertSAcmeDns.
  ///
  /// In en, this message translates to:
  /// **'{p0} TLS cert(s) · {p1} ACME DNS authenticator(s)'**
  String opsTlsCertSAcmeDns(String p0, String p1);

  /// No description provided for @opsWebuiTlsCertificatesAcme.
  ///
  /// In en, this message translates to:
  /// **'WebUI TLS Certificates & ACME'**
  String get opsWebuiTlsCertificatesAcme;

  /// No description provided for @opsText.
  ///
  /// In en, this message translates to:
  /// **'{p0}'**
  String opsText(String p0);

  /// No description provided for @opsExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get opsExpired;

  /// No description provided for @opsCreateSelfSignedCert.
  ///
  /// In en, this message translates to:
  /// **'Create Self-Signed Cert'**
  String get opsCreateSelfSignedCert;

  /// No description provided for @opsAddAcmeDnsAuth.
  ///
  /// In en, this message translates to:
  /// **'Add ACME DNS Auth'**
  String get opsAddAcmeDnsAuth;

  /// No description provided for @opsNoTlsCertificatesReturnedBy.
  ///
  /// In en, this message translates to:
  /// **'No TLS certificates returned by server.'**
  String get opsNoTlsCertificatesReturnedBy;

  /// No description provided for @opsActiveUi.
  ///
  /// In en, this message translates to:
  /// **'Active UI'**
  String get opsActiveUi;

  /// No description provided for @opsExpiredD.
  ///
  /// In en, this message translates to:
  /// **' · Expired {p0}d'**
  String opsExpiredD(String p0);

  /// No description provided for @opsUseForWebui.
  ///
  /// In en, this message translates to:
  /// **'Use for WebUI'**
  String get opsUseForWebui;

  /// No description provided for @opsActiveWebuiCertificateCannotBe.
  ///
  /// In en, this message translates to:
  /// **'Active WebUI certificate cannot be deleted'**
  String get opsActiveWebuiCertificateCannotBe;

  /// No description provided for @opsDeleteUnusedCert.
  ///
  /// In en, this message translates to:
  /// **'Delete unused cert'**
  String get opsDeleteUnusedCert;

  /// No description provided for @opsAcmeDns01Authenticators.
  ///
  /// In en, this message translates to:
  /// **'ACME DNS-01 Authenticators ({p0})'**
  String opsAcmeDns01Authenticators(String p0);

  /// No description provided for @opsNoAcmeDns01Authenticators.
  ///
  /// In en, this message translates to:
  /// **'No ACME DNS-01 authenticators configured yet.'**
  String get opsNoAcmeDns01Authenticators;

  /// No description provided for @opsDeleteAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Delete authenticator'**
  String get opsDeleteAuthenticator;

  /// No description provided for @opsCreatedSelfSignedTlsCertificate.
  ///
  /// In en, this message translates to:
  /// **'Created self-signed TLS certificate \"{p0}\"'**
  String opsCreatedSelfSignedTlsCertificate(String p0);

  /// No description provided for @opsCreateSelfSignedTlsCertificate.
  ///
  /// In en, this message translates to:
  /// **'Create Self-Signed TLS Certificate'**
  String get opsCreateSelfSignedTlsCertificate;

  /// No description provided for @opsReplaceAnExpiredOrExpiring.
  ///
  /// In en, this message translates to:
  /// **'Replace an expired or expiring TrueNAS built-in certificate in one step'**
  String get opsReplaceAnExpiredOrExpiring;

  /// No description provided for @opsCertificateName.
  ///
  /// In en, this message translates to:
  /// **'Certificate Name'**
  String get opsCertificateName;

  /// No description provided for @opsAlphanumericUnderscoreHyphenOnly.
  ///
  /// In en, this message translates to:
  /// **'Alphanumeric, underscore, hyphen only'**
  String get opsAlphanumericUnderscoreHyphenOnly;

  /// No description provided for @opsCommonNameCn.
  ///
  /// In en, this message translates to:
  /// **'Common Name (CN)'**
  String get opsCommonNameCn;

  /// No description provided for @opsSubjectAlternativeNamesCommaOr.
  ///
  /// In en, this message translates to:
  /// **'Subject Alternative Names (comma or newline separated)'**
  String get opsSubjectAlternativeNamesCommaOr;

  /// No description provided for @opsCertificateLifetime.
  ///
  /// In en, this message translates to:
  /// **'Certificate Lifetime'**
  String get opsCertificateLifetime;

  /// No description provided for @ops825Days22Years.
  ///
  /// In en, this message translates to:
  /// **'825 days (~2.2 years, Apple/Browser safe)'**
  String get ops825Days22Years;

  /// No description provided for @ops3650Days10YearsHomelab.
  ///
  /// In en, this message translates to:
  /// **'3650 days (10 years, homelab long-term)'**
  String get ops3650Days10YearsHomelab;

  /// No description provided for @opsActivateImmediatelyForTruenasWebui.
  ///
  /// In en, this message translates to:
  /// **'Activate immediately for TrueNAS WebUI'**
  String get opsActivateImmediatelyForTruenasWebui;

  /// No description provided for @opsPreviewCreate.
  ///
  /// In en, this message translates to:
  /// **'Preview & Create'**
  String get opsPreviewCreate;

  /// No description provided for @opsSavedAcmeDnsAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Saved ACME DNS authenticator \"{p0}\"'**
  String opsSavedAcmeDnsAuthenticator(String p0);

  /// No description provided for @opsAddAcmeDns01Authenticator.
  ///
  /// In en, this message translates to:
  /// **'Add ACME DNS-01 Authenticator'**
  String get opsAddAcmeDns01Authenticator;

  /// No description provided for @opsAutomatesLetSEncryptDns.
  ///
  /// In en, this message translates to:
  /// **'Automates Let\'s Encrypt DNS-01 renewals; secret tokens are masked in Dry-Run'**
  String get opsAutomatesLetSEncryptDns;

  /// No description provided for @opsAuthenticatorName.
  ///
  /// In en, this message translates to:
  /// **'Authenticator Name'**
  String get opsAuthenticatorName;

  /// No description provided for @opsDnsProvider.
  ///
  /// In en, this message translates to:
  /// **'DNS Provider'**
  String get opsDnsProvider;

  /// No description provided for @opsCloudflareEmailOptional.
  ///
  /// In en, this message translates to:
  /// **'Cloudflare Email (optional)'**
  String get opsCloudflareEmailOptional;

  /// No description provided for @opsOvhEndpoint.
  ///
  /// In en, this message translates to:
  /// **'OVH Endpoint'**
  String get opsOvhEndpoint;

  /// No description provided for @opsPreviewSave.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save'**
  String get opsPreviewSave;

  /// No description provided for @prot321DataProtection.
  ///
  /// In en, this message translates to:
  /// **'3-2-1 Data Protection Posture'**
  String get prot321DataProtection;

  /// No description provided for @protBackupCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Backup & Cloud Sync'**
  String get protBackupCloudSync;

  /// No description provided for @prot321BackupWizard.
  ///
  /// In en, this message translates to:
  /// **'3-2-1 Backup Wizard'**
  String get prot321BackupWizard;

  /// No description provided for @protBackupWizard.
  ///
  /// In en, this message translates to:
  /// **'Backup Wizard'**
  String get protBackupWizard;

  /// No description provided for @protLocalSnapshots.
  ///
  /// In en, this message translates to:
  /// **'Local Snapshots ({p0})'**
  String protLocalSnapshots(String p0);

  /// No description provided for @protCloudSyncRestic.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync & Restic ({p0})'**
  String protCloudSyncRestic(String p0);

  /// No description provided for @protCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Cloud Backup ({p0})'**
  String protCloudBackup(String p0);

  /// No description provided for @protReplicationRsync.
  ///
  /// In en, this message translates to:
  /// **'Replication & Rsync ({p0})'**
  String protReplicationRsync(String p0);

  /// No description provided for @protPeriodicSnapshotTasks.
  ///
  /// In en, this message translates to:
  /// **'Periodic Snapshot Tasks'**
  String get protPeriodicSnapshotTasks;

  /// No description provided for @protLocalUndoSnapshots.
  ///
  /// In en, this message translates to:
  /// **'Local Undo Snapshots'**
  String get protLocalUndoSnapshots;

  /// No description provided for @protEnabled.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 task} other{{count} tasks}} ({enabled} enabled)'**
  String protEnabled(int count, int enabled);

  /// No description provided for @protNoPeriodicSnapshotTasksYet.
  ///
  /// In en, this message translates to:
  /// **'No periodic snapshot tasks yet. Add daily snapshots for critical datasets.'**
  String get protNoPeriodicSnapshotTasksYet;

  /// No description provided for @protAddSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Add Snapshot Task'**
  String get protAddSnapshotTask;

  /// No description provided for @protCloudSyncTasks.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync Tasks'**
  String get protCloudSyncTasks;

  /// No description provided for @protEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Cloud Backup'**
  String get protEncryptedCloudBackup;

  /// No description provided for @protS3B2WebdavSftp.
  ///
  /// In en, this message translates to:
  /// **'S3 / Aliyun OSS / B2 / WebDAV / SFTP • {count, plural, =1{1 task} other{{count} tasks}}'**
  String protS3B2WebdavSftp(int count);

  /// No description provided for @protNoCloudSyncTasksConfigured.
  ///
  /// In en, this message translates to:
  /// **'No Cloud Sync tasks configured yet.'**
  String get protNoCloudSyncTasksConfigured;

  /// No description provided for @protAddCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Add Cloud Sync Task'**
  String get protAddCloudSyncTask;

  /// No description provided for @protEncryptedCloudBackupRestic.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Cloud Backup (Restic)'**
  String get protEncryptedCloudBackupRestic;

  /// No description provided for @protDeduplicatedEncryptedBackups.
  ///
  /// In en, this message translates to:
  /// **'Deduplicated encrypted backups • {count, plural, =1{1 task} other{{count} tasks}}'**
  String protDeduplicatedEncryptedBackups(int count);

  /// No description provided for @protNoEncryptedCloudBackupTasks.
  ///
  /// In en, this message translates to:
  /// **'No encrypted cloud backup tasks yet.'**
  String get protNoEncryptedCloudBackupTasks;

  /// No description provided for @protAddEncryptedBackup.
  ///
  /// In en, this message translates to:
  /// **'Add Encrypted Backup'**
  String get protAddEncryptedBackup;

  /// No description provided for @protZfsReplicationTasks.
  ///
  /// In en, this message translates to:
  /// **'ZFS Replication Tasks'**
  String get protZfsReplicationTasks;

  /// No description provided for @protLocalOrSshZfsReplication.
  ///
  /// In en, this message translates to:
  /// **'Local or SSH ZFS replication • {count, plural, =1{1 task} other{{count} tasks}}'**
  String protLocalOrSshZfsReplication(int count);

  /// No description provided for @protNoZfsReplicationTasksConfigured.
  ///
  /// In en, this message translates to:
  /// **'No ZFS replication tasks configured.'**
  String get protNoZfsReplicationTasksConfigured;

  /// No description provided for @protAddReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'Add Replication Task'**
  String get protAddReplicationTask;

  /// No description provided for @protRsyncSynchronizationTasks.
  ///
  /// In en, this message translates to:
  /// **'Rsync Synchronization Tasks'**
  String get protRsyncSynchronizationTasks;

  /// No description provided for @protCrossNasFileSynchronization.
  ///
  /// In en, this message translates to:
  /// **'Cross-NAS file synchronization • {count, plural, =1{1 task} other{{count} tasks}}'**
  String protCrossNasFileSynchronization(int count);

  /// No description provided for @protNoRsyncTasksConfigured.
  ///
  /// In en, this message translates to:
  /// **'No Rsync tasks configured.'**
  String get protNoRsyncTasksConfigured;

  /// No description provided for @protAddRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Add Rsync Task'**
  String get protAddRsyncTask;

  /// No description provided for @protCloudCredentialsSshKeychain.
  ///
  /// In en, this message translates to:
  /// **'Cloud Credentials & SSH Keychain'**
  String get protCloudCredentialsSshKeychain;

  /// No description provided for @protSavedCloudCredentials.
  ///
  /// In en, this message translates to:
  /// **'Saved Cloud Credentials'**
  String get protSavedCloudCredentials;

  /// No description provided for @protSavedCloudAccountS.
  ///
  /// In en, this message translates to:
  /// **'{p0} saved cloud account(s)'**
  String protSavedCloudAccountS(String p0);

  /// No description provided for @protCloudCredentials.
  ///
  /// In en, this message translates to:
  /// **'Cloud Credentials'**
  String get protCloudCredentials;

  /// No description provided for @protAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get protAdd;

  /// No description provided for @protCredentialDeleted.
  ///
  /// In en, this message translates to:
  /// **'Credential deleted'**
  String get protCredentialDeleted;

  /// No description provided for @protSshKeychain.
  ///
  /// In en, this message translates to:
  /// **'SSH Keychain'**
  String get protSshKeychain;

  /// No description provided for @protCopyPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Copy Public Key'**
  String get protCopyPublicKey;

  /// No description provided for @protPublicKeyCopied.
  ///
  /// In en, this message translates to:
  /// **'Public key copied'**
  String get protPublicKeyCopied;

  /// No description provided for @protSshCredentialDeleted.
  ///
  /// In en, this message translates to:
  /// **'SSH credential deleted'**
  String get protSshCredentialDeleted;

  /// No description provided for @protSnapshotTriggered.
  ///
  /// In en, this message translates to:
  /// **'Snapshot triggered'**
  String get protSnapshotTriggered;

  /// No description provided for @protPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get protPaused;

  /// No description provided for @protPauseTask.
  ///
  /// In en, this message translates to:
  /// **'Pause task'**
  String get protPauseTask;

  /// No description provided for @protEnableTask.
  ///
  /// In en, this message translates to:
  /// **'Enable task'**
  String get protEnableTask;

  /// No description provided for @protRunNow.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get protRunNow;

  /// No description provided for @protSnapshotTaskDeleted.
  ///
  /// In en, this message translates to:
  /// **'Snapshot task deleted'**
  String get protSnapshotTaskDeleted;

  /// No description provided for @protCloudSyncCompleted.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync completed'**
  String get protCloudSyncCompleted;

  /// No description provided for @protSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get protSyncNow;

  /// No description provided for @protCloudSyncAborted.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync aborted'**
  String get protCloudSyncAborted;

  /// No description provided for @protCloudSyncDeleted.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync deleted'**
  String get protCloudSyncDeleted;

  /// No description provided for @protKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get protKeep;

  /// No description provided for @protEncryptedBackupCompleted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted backup completed'**
  String get protEncryptedBackupCompleted;

  /// No description provided for @protBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Backup Now'**
  String get protBackupNow;

  /// No description provided for @protCloudBackupDeleted.
  ///
  /// In en, this message translates to:
  /// **'Cloud Backup deleted'**
  String get protCloudBackupDeleted;

  /// No description provided for @protReplicationCompleted.
  ///
  /// In en, this message translates to:
  /// **'Replication completed'**
  String get protReplicationCompleted;

  /// No description provided for @protReplicationDeleted.
  ///
  /// In en, this message translates to:
  /// **'Replication deleted'**
  String get protReplicationDeleted;

  /// No description provided for @protRsyncCompleted.
  ///
  /// In en, this message translates to:
  /// **'Rsync completed'**
  String get protRsyncCompleted;

  /// No description provided for @protRsyncTaskDeleted.
  ///
  /// In en, this message translates to:
  /// **'Rsync task deleted'**
  String get protRsyncTaskDeleted;

  /// No description provided for @protScheduleFrequency.
  ///
  /// In en, this message translates to:
  /// **'Schedule Frequency'**
  String get protScheduleFrequency;

  /// No description provided for @protWeeklySun.
  ///
  /// In en, this message translates to:
  /// **'Weekly Sun'**
  String get protWeeklySun;

  /// No description provided for @protCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get protCustom;

  /// No description provided for @protHour023Or.
  ///
  /// In en, this message translates to:
  /// **'Hour (0-23 or *)'**
  String get protHour023Or;

  /// No description provided for @protMinute0059.
  ///
  /// In en, this message translates to:
  /// **'Minute (00-59)'**
  String get protMinute0059;

  /// No description provided for @protDowSun.
  ///
  /// In en, this message translates to:
  /// **'DOW (* / sun)'**
  String get protDowSun;

  /// No description provided for @protPeriodicSnapshotTaskSaved.
  ///
  /// In en, this message translates to:
  /// **'Periodic snapshot task saved'**
  String get protPeriodicSnapshotTaskSaved;

  /// No description provided for @protEditPeriodicSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Edit Periodic Snapshot Task'**
  String get protEditPeriodicSnapshotTask;

  /// No description provided for @protNewPeriodicSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'New Periodic Snapshot Task'**
  String get protNewPeriodicSnapshotTask;

  /// No description provided for @protTargetDataset.
  ///
  /// In en, this message translates to:
  /// **'Target Dataset'**
  String get protTargetDataset;

  /// No description provided for @protRetentionLifetime.
  ///
  /// In en, this message translates to:
  /// **'Retention Lifetime'**
  String get protRetentionLifetime;

  /// No description provided for @protUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get protUnit;

  /// No description provided for @protHours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get protHours;

  /// No description provided for @protDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get protDays;

  /// No description provided for @protWeeks.
  ///
  /// In en, this message translates to:
  /// **'Weeks'**
  String get protWeeks;

  /// No description provided for @protMonths.
  ///
  /// In en, this message translates to:
  /// **'Months'**
  String get protMonths;

  /// No description provided for @protYears.
  ///
  /// In en, this message translates to:
  /// **'Years'**
  String get protYears;

  /// No description provided for @protRecursiveIncludeChildDatasets.
  ///
  /// In en, this message translates to:
  /// **'Recursive (include child datasets)'**
  String get protRecursiveIncludeChildDatasets;

  /// No description provided for @protTaskEnabled.
  ///
  /// In en, this message translates to:
  /// **'Task enabled'**
  String get protTaskEnabled;

  /// No description provided for @protVerifiedOk.
  ///
  /// In en, this message translates to:
  /// **'Verified OK: {p0}'**
  String protVerifiedOk(String p0);

  /// No description provided for @protVerificationFailed.
  ///
  /// In en, this message translates to:
  /// **'Verification failed: {p0}'**
  String protVerificationFailed(String p0);

  /// No description provided for @protCloudStorageCredentialSaved.
  ///
  /// In en, this message translates to:
  /// **'Cloud storage credential saved'**
  String get protCloudStorageCredentialSaved;

  /// No description provided for @protAccountIdKeyId.
  ///
  /// In en, this message translates to:
  /// **'Account ID / Key ID'**
  String get protAccountIdKeyId;

  /// No description provided for @protAccessKeyId.
  ///
  /// In en, this message translates to:
  /// **'Access Key ID'**
  String get protAccessKeyId;

  /// No description provided for @protApplicationKeyRedacted.
  ///
  /// In en, this message translates to:
  /// **'Application Key (redacted)'**
  String get protApplicationKeyRedacted;

  /// No description provided for @protPasswordRedacted.
  ///
  /// In en, this message translates to:
  /// **'Password (redacted)'**
  String get protPasswordRedacted;

  /// No description provided for @protSecretAccessKeyRedacted.
  ///
  /// In en, this message translates to:
  /// **'Secret Access Key (redacted)'**
  String get protSecretAccessKeyRedacted;

  /// No description provided for @protWebdavUrl.
  ///
  /// In en, this message translates to:
  /// **'WebDAV URL'**
  String get protWebdavUrl;

  /// No description provided for @protSftpHost.
  ///
  /// In en, this message translates to:
  /// **'SFTP Host'**
  String get protSftpHost;

  /// No description provided for @protCustomEndpointOptional.
  ///
  /// In en, this message translates to:
  /// **'Custom Endpoint (optional)'**
  String get protCustomEndpointOptional;

  /// No description provided for @protEditCloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Edit Cloud Credential'**
  String get protEditCloudCredential;

  /// No description provided for @protAddCloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Add Cloud Credential'**
  String get protAddCloudCredential;

  /// No description provided for @protCredentialName.
  ///
  /// In en, this message translates to:
  /// **'Credential Name'**
  String get protCredentialName;

  /// No description provided for @protEGBackblazeB2Offsite.
  ///
  /// In en, this message translates to:
  /// **'e.g. Backblaze B2 Offsite'**
  String get protEGBackblazeB2Offsite;

  /// No description provided for @protProviderType.
  ///
  /// In en, this message translates to:
  /// **'Provider Type'**
  String get protProviderType;

  /// No description provided for @protAmazonS3S3Compatible.
  ///
  /// In en, this message translates to:
  /// **'Amazon S3 / S3-Compatible'**
  String get protAmazonS3S3Compatible;

  /// No description provided for @protWebdav.
  ///
  /// In en, this message translates to:
  /// **'WebDAV'**
  String get protWebdav;

  /// No description provided for @protServiceAccountCredentialsJson.
  ///
  /// In en, this message translates to:
  /// **'Service Account Credentials JSON'**
  String get protServiceAccountCredentialsJson;

  /// No description provided for @protWebdavVendor.
  ///
  /// In en, this message translates to:
  /// **'WebDAV Vendor'**
  String get protWebdavVendor;

  /// No description provided for @protRegionOptional.
  ///
  /// In en, this message translates to:
  /// **'Region (optional)'**
  String get protRegionOptional;

  /// No description provided for @protVerifyConnection.
  ///
  /// In en, this message translates to:
  /// **'Verify Connection'**
  String get protVerifyConnection;

  /// No description provided for @protPleaseAddACloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Please add a cloud credential first'**
  String get protPleaseAddACloudCredential;

  /// No description provided for @protCloudSyncTaskSaved.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync task saved'**
  String get protCloudSyncTaskSaved;

  /// No description provided for @protEditCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'Edit Cloud Sync Task'**
  String get protEditCloudSyncTask;

  /// No description provided for @protNewCloudSyncTask.
  ///
  /// In en, this message translates to:
  /// **'New Cloud Sync Task'**
  String get protNewCloudSyncTask;

  /// No description provided for @protTaskDescription.
  ///
  /// In en, this message translates to:
  /// **'Task Description'**
  String get protTaskDescription;

  /// No description provided for @protEGPhotosOffsiteSync.
  ///
  /// In en, this message translates to:
  /// **'e.g. Photos Offsite Sync'**
  String get protEGPhotosOffsiteSync;

  /// No description provided for @protNoCloudStorageAccountYet.
  ///
  /// In en, this message translates to:
  /// **'No cloud storage account yet — add & verify one inline right here.'**
  String get protNoCloudStorageAccountYet;

  /// No description provided for @protAddAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Account'**
  String get protAddAccount;

  /// No description provided for @protCloudAccount.
  ///
  /// In en, this message translates to:
  /// **'Cloud Account'**
  String get protCloudAccount;

  /// No description provided for @protAddVerifyAccount.
  ///
  /// In en, this message translates to:
  /// **'Add & Verify Account'**
  String get protAddVerifyAccount;

  /// No description provided for @protLocalPath.
  ///
  /// In en, this message translates to:
  /// **'Local Path'**
  String get protLocalPath;

  /// No description provided for @protBucketIfS3B2.
  ///
  /// In en, this message translates to:
  /// **'Bucket (if S3/B2)'**
  String get protBucketIfS3B2;

  /// No description provided for @protRemoteFolder.
  ///
  /// In en, this message translates to:
  /// **'Remote Folder'**
  String get protRemoteFolder;

  /// No description provided for @protDirection.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get protDirection;

  /// No description provided for @protPushUpload.
  ///
  /// In en, this message translates to:
  /// **'PUSH (Upload)'**
  String get protPushUpload;

  /// No description provided for @protPullDownload.
  ///
  /// In en, this message translates to:
  /// **'PULL (Download)'**
  String get protPullDownload;

  /// No description provided for @protCopySafe.
  ///
  /// In en, this message translates to:
  /// **'COPY (Safe)'**
  String get protCopySafe;

  /// No description provided for @protSyncMirror.
  ///
  /// In en, this message translates to:
  /// **'SYNC (Mirror)'**
  String get protSyncMirror;

  /// No description provided for @protMove.
  ///
  /// In en, this message translates to:
  /// **'MOVE'**
  String get protMove;

  /// No description provided for @protClientSideEncryption.
  ///
  /// In en, this message translates to:
  /// **'Client-side Encryption'**
  String get protClientSideEncryption;

  /// No description provided for @protEncryptFilesBeforeLeavingTruenas.
  ///
  /// In en, this message translates to:
  /// **'Encrypt files before leaving TrueNAS'**
  String get protEncryptFilesBeforeLeavingTruenas;

  /// No description provided for @protEncryptionPasswordRedacted.
  ///
  /// In en, this message translates to:
  /// **'Encryption Password (redacted)'**
  String get protEncryptionPasswordRedacted;

  /// No description provided for @protEncryptionSaltOptional.
  ///
  /// In en, this message translates to:
  /// **'Encryption Salt (optional)'**
  String get protEncryptionSaltOptional;

  /// No description provided for @protResticBackupRequiresAnEncryption.
  ///
  /// In en, this message translates to:
  /// **'Restic backup requires an encryption password'**
  String get protResticBackupRequiresAnEncryption;

  /// No description provided for @protEncryptedCloudBackupSaved.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Cloud Backup saved'**
  String get protEncryptedCloudBackupSaved;

  /// No description provided for @protEditEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Edit Encrypted Cloud Backup'**
  String get protEditEncryptedCloudBackup;

  /// No description provided for @protNewEncryptedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'New Encrypted Cloud Backup'**
  String get protNewEncryptedCloudBackup;

  /// No description provided for @protDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get protDescription;

  /// No description provided for @protCloudCredential.
  ///
  /// In en, this message translates to:
  /// **'Cloud Credential'**
  String get protCloudCredential;

  /// No description provided for @protSourcePath.
  ///
  /// In en, this message translates to:
  /// **'Source Path'**
  String get protSourcePath;

  /// No description provided for @protBucket.
  ///
  /// In en, this message translates to:
  /// **'Bucket'**
  String get protBucket;

  /// No description provided for @protRepoFolder.
  ///
  /// In en, this message translates to:
  /// **'Repo Folder'**
  String get protRepoFolder;

  /// No description provided for @protKeepLast.
  ///
  /// In en, this message translates to:
  /// **'Keep Last'**
  String get protKeepLast;

  /// No description provided for @protSshKeychainCredentialSaved.
  ///
  /// In en, this message translates to:
  /// **'SSH keychain credential saved'**
  String get protSshKeychainCredentialSaved;

  /// No description provided for @protAddSshKeychainCredential.
  ///
  /// In en, this message translates to:
  /// **'Add SSH Keychain Credential'**
  String get protAddSshKeychainCredential;

  /// No description provided for @protSshKeyPair.
  ///
  /// In en, this message translates to:
  /// **'SSH Key Pair'**
  String get protSshKeyPair;

  /// No description provided for @protSshConnection.
  ///
  /// In en, this message translates to:
  /// **'SSH Connection'**
  String get protSshConnection;

  /// No description provided for @protGenerateKeyPair.
  ///
  /// In en, this message translates to:
  /// **'Generate Key Pair'**
  String get protGenerateKeyPair;

  /// No description provided for @protPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Public Key'**
  String get protPublicKey;

  /// No description provided for @protPrivateKeyRedacted.
  ///
  /// In en, this message translates to:
  /// **'Private Key (redacted)'**
  String get protPrivateKeyRedacted;

  /// No description provided for @protRemoteHost.
  ///
  /// In en, this message translates to:
  /// **'Remote Host'**
  String get protRemoteHost;

  /// No description provided for @protUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get protUsername;

  /// No description provided for @protLocalKeyPair.
  ///
  /// In en, this message translates to:
  /// **'Local Key Pair'**
  String get protLocalKeyPair;

  /// No description provided for @protScanRemoteHostKey.
  ///
  /// In en, this message translates to:
  /// **'Scan Remote Host Key'**
  String get protScanRemoteHostKey;

  /// No description provided for @protRemoteHostKey.
  ///
  /// In en, this message translates to:
  /// **'Remote Host Key'**
  String get protRemoteHostKey;

  /// No description provided for @protZfsReplicationTaskSaved.
  ///
  /// In en, this message translates to:
  /// **'ZFS Replication task saved'**
  String get protZfsReplicationTaskSaved;

  /// No description provided for @protEditZfsReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'Edit ZFS Replication Task'**
  String get protEditZfsReplicationTask;

  /// No description provided for @protNewZfsReplicationTask.
  ///
  /// In en, this message translates to:
  /// **'New ZFS Replication Task'**
  String get protNewZfsReplicationTask;

  /// No description provided for @protTaskName.
  ///
  /// In en, this message translates to:
  /// **'Task Name'**
  String get protTaskName;

  /// No description provided for @protTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get protTransport;

  /// No description provided for @protLocal.
  ///
  /// In en, this message translates to:
  /// **'LOCAL'**
  String get protLocal;

  /// No description provided for @protPush.
  ///
  /// In en, this message translates to:
  /// **'PUSH'**
  String get protPush;

  /// No description provided for @protPull.
  ///
  /// In en, this message translates to:
  /// **'PULL'**
  String get protPull;

  /// No description provided for @protSourceDataset.
  ///
  /// In en, this message translates to:
  /// **'Source Dataset'**
  String get protSourceDataset;

  /// No description provided for @protBindPeriodicSnapshotTasksRecommended.
  ///
  /// In en, this message translates to:
  /// **'Bind Periodic Snapshot Tasks (Recommended)'**
  String get protBindPeriodicSnapshotTasksRecommended;

  /// No description provided for @protSnapshotNamingSchemaAlsoInclude.
  ///
  /// In en, this message translates to:
  /// **'Snapshot Naming Schema (also_include_naming_schema)'**
  String get protSnapshotNamingSchemaAlsoInclude;

  /// No description provided for @protPullSnapshotNamingSchemaNaming.
  ///
  /// In en, this message translates to:
  /// **'Pull Snapshot Naming Schema (naming_schema)'**
  String get protPullSnapshotNamingSchemaNaming;

  /// No description provided for @protRequiredWhenNoPeriodicSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Required when no periodic snapshot task is bound'**
  String get protRequiredWhenNoPeriodicSnapshot;

  /// No description provided for @protBoundToPeriodicSnapshotTask.
  ///
  /// In en, this message translates to:
  /// **'Bound to periodic snapshot task(s): replication runs automatically after snapshots complete.'**
  String get protBoundToPeriodicSnapshotTask;

  /// No description provided for @protRecursive.
  ///
  /// In en, this message translates to:
  /// **'Recursive'**
  String get protRecursive;

  /// No description provided for @protRsyncTaskSaved.
  ///
  /// In en, this message translates to:
  /// **'Rsync task saved'**
  String get protRsyncTaskSaved;

  /// No description provided for @protEditRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'Edit Rsync Task'**
  String get protEditRsyncTask;

  /// No description provided for @protNewRsyncTask.
  ///
  /// In en, this message translates to:
  /// **'New Rsync Task'**
  String get protNewRsyncTask;

  /// No description provided for @protMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get protMode;

  /// No description provided for @protSshAuthKeychainCredentialRecommended.
  ///
  /// In en, this message translates to:
  /// **'SSH Auth (Keychain Credential Recommended)'**
  String get protSshAuthKeychainCredentialRecommended;

  /// No description provided for @protManualHostUserPrivateKey.
  ///
  /// In en, this message translates to:
  /// **'Manual Host + User Private Key'**
  String get protManualHostUserPrivateKey;

  /// No description provided for @protSshPort.
  ///
  /// In en, this message translates to:
  /// **'SSH Port'**
  String get protSshPort;

  /// No description provided for @protUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get protUser;

  /// No description provided for @protAutoScanRemoteHostKey.
  ///
  /// In en, this message translates to:
  /// **'Auto-scan Remote Host Key (ssh_keyscan)'**
  String get protAutoScanRemoteHostKey;

  /// No description provided for @protRemotePath.
  ///
  /// In en, this message translates to:
  /// **'Remote Path'**
  String get protRemotePath;

  /// No description provided for @protRemoteModule.
  ///
  /// In en, this message translates to:
  /// **'Remote Module'**
  String get protRemoteModule;

  /// No description provided for @protCompressTransfer.
  ///
  /// In en, this message translates to:
  /// **'Compress transfer'**
  String get protCompressTransfer;

  /// No description provided for @protDeleteExtraFilesOnDestination.
  ///
  /// In en, this message translates to:
  /// **'Delete extra files on destination'**
  String get protDeleteExtraFilesOnDestination;

  /// No description provided for @protGolden321Rule.
  ///
  /// In en, this message translates to:
  /// **'Golden 3-2-1 rule: 3 copies, 2 media types, 1 offsite copy. Pick a folder and protection layer to prefill safe defaults.'**
  String get protGolden321Rule;

  /// No description provided for @protChooseASharedSpaceAnd.
  ///
  /// In en, this message translates to:
  /// **'Choose a shared space and backup layer to prefill safe default schedules.'**
  String get protChooseASharedSpaceAnd;

  /// No description provided for @protStep1ChooseDatasetTo.
  ///
  /// In en, this message translates to:
  /// **'Step 1: Choose Dataset to Protect'**
  String get protStep1ChooseDatasetTo;

  /// No description provided for @protStep2ChooseProtectionLayer.
  ///
  /// In en, this message translates to:
  /// **'Step 2: Choose Protection Layer'**
  String get protStep2ChooseProtectionLayer;

  /// No description provided for @protLocalAutoSnapshots.
  ///
  /// In en, this message translates to:
  /// **'Local Auto-Snapshots'**
  String get protLocalAutoSnapshots;

  /// No description provided for @protInstantZeroOverheadRollback.
  ///
  /// In en, this message translates to:
  /// **'Instant zero-overhead rollback'**
  String get protInstantZeroOverheadRollback;

  /// No description provided for @protCloudSyncS3B2Webdav.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync (S3 / B2 / WebDAV)'**
  String get protCloudSyncS3B2Webdav;

  /// No description provided for @protScheduledOffsiteCloudSync.
  ///
  /// In en, this message translates to:
  /// **'Scheduled offsite cloud sync'**
  String get protScheduledOffsiteCloudSync;

  /// No description provided for @protEncryptedDeduplicatedCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Deduplicated Cloud Backup'**
  String get protEncryptedDeduplicatedCloudBackup;

  /// No description provided for @protMultiVersionEncryptedResticBackup.
  ///
  /// In en, this message translates to:
  /// **'Multi-version encrypted Restic backup'**
  String get protMultiVersionEncryptedResticBackup;

  /// No description provided for @protZfsPoolOffsiteReplication.
  ///
  /// In en, this message translates to:
  /// **'ZFS Pool / Offsite Replication'**
  String get protZfsPoolOffsiteReplication;

  /// No description provided for @protFastBlockLevelZfsReplication.
  ///
  /// In en, this message translates to:
  /// **'Fast block-level ZFS replication'**
  String get protFastBlockLevelZfsReplication;

  /// No description provided for @protConfigureTask.
  ///
  /// In en, this message translates to:
  /// **'Configure Task'**
  String get protConfigureTask;

  /// No description provided for @shrNativeS3ObjectBuckets.
  ///
  /// In en, this message translates to:
  /// **'Native S3 Object Buckets'**
  String get shrNativeS3ObjectBuckets;

  /// No description provided for @shrLoadingS3BucketsKeys.
  ///
  /// In en, this message translates to:
  /// **'Loading S3 buckets & keys…'**
  String get shrLoadingS3BucketsKeys;

  /// No description provided for @shrEachBucketMapsDirectlyTo.
  ///
  /// In en, this message translates to:
  /// **'Each bucket maps directly to a ZFS dataset inheriting snapshots & quotas, or exposes existing SMB/NFS datasets read-only via DATASET layout.'**
  String get shrEachBucketMapsDirectlyTo;

  /// No description provided for @shrNoNativeS3BucketsConfigured.
  ///
  /// In en, this message translates to:
  /// **'No native S3 buckets configured.'**
  String get shrNoNativeS3BucketsConfigured;

  /// No description provided for @shrDatasetRo.
  ///
  /// In en, this message translates to:
  /// **'DATASET RO'**
  String get shrDatasetRo;

  /// No description provided for @shrBucketRw.
  ///
  /// In en, this message translates to:
  /// **'BUCKET RW'**
  String get shrBucketRw;

  /// No description provided for @shrOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get shrOwner;

  /// No description provided for @shrDeregisterBucket.
  ///
  /// In en, this message translates to:
  /// **'Deregister bucket'**
  String get shrDeregisterBucket;

  /// No description provided for @shrCreateS3Bucket.
  ///
  /// In en, this message translates to:
  /// **'Create S3 Bucket'**
  String get shrCreateS3Bucket;

  /// No description provided for @shrS3ServiceSettings.
  ///
  /// In en, this message translates to:
  /// **'S3 Service Settings'**
  String get shrS3ServiceSettings;

  /// No description provided for @shrS3Sigv4AccessKeys.
  ///
  /// In en, this message translates to:
  /// **'S3 SigV4 Access Keys'**
  String get shrS3Sigv4AccessKeys;

  /// No description provided for @shrAccessKeySS3Sigv4.
  ///
  /// In en, this message translates to:
  /// **'{p0} access key(s) • S3 SigV4 only (cannot access TrueNAS API)'**
  String shrAccessKeySS3Sigv4(String p0);

  /// No description provided for @shrNoS3AccessKeysIssued.
  ///
  /// In en, this message translates to:
  /// **'No S3 access keys issued yet.'**
  String get shrNoS3AccessKeysIssued;

  /// No description provided for @shrManageBuckets.
  ///
  /// In en, this message translates to:
  /// **'Manage Buckets'**
  String get shrManageBuckets;

  /// No description provided for @shrRevokeKey.
  ///
  /// In en, this message translates to:
  /// **'Revoke key'**
  String get shrRevokeKey;

  /// No description provided for @shrIssueS3AccessKey.
  ///
  /// In en, this message translates to:
  /// **'Issue S3 Access Key'**
  String get shrIssueS3AccessKey;

  /// No description provided for @shrDeregisteredS3BucketZfsDataset.
  ///
  /// In en, this message translates to:
  /// **'Deregistered S3 bucket \"{p0}\" (ZFS dataset intact)'**
  String shrDeregisteredS3BucketZfsDataset(String p0);

  /// No description provided for @shrRevokedS3AccessKey.
  ///
  /// In en, this message translates to:
  /// **'Revoked S3 access key \"{p0}\"'**
  String shrRevokedS3AccessKey(String p0);

  /// No description provided for @shrBucketNameMustBe3.
  ///
  /// In en, this message translates to:
  /// **'Bucket name must be 3–63 lowercase DNS characters (a-z, 0-9, ., -), no \"..\" or IP'**
  String get shrBucketNameMustBe3;

  /// No description provided for @shrOwnerUsernameIsRequired.
  ///
  /// In en, this message translates to:
  /// **'Owner username is required'**
  String get shrOwnerUsernameIsRequired;

  /// No description provided for @shrDatasetLayoutRequiresAnExisting.
  ///
  /// In en, this message translates to:
  /// **'DATASET layout requires an existing ZFS dataset name (e.g. tank/photos)'**
  String get shrDatasetLayoutRequiresAnExisting;

  /// No description provided for @shrSavedS3Bucket.
  ///
  /// In en, this message translates to:
  /// **'Saved S3 bucket \"{p0}\"'**
  String shrSavedS3Bucket(String p0);

  /// No description provided for @shrEditS3Bucket.
  ///
  /// In en, this message translates to:
  /// **'Edit S3 Bucket'**
  String get shrEditS3Bucket;

  /// No description provided for @shrBucketNameLowercaseDns.
  ///
  /// In en, this message translates to:
  /// **'Bucket Name (lowercase DNS)'**
  String get shrBucketNameLowercaseDns;

  /// No description provided for @shrBucketLayout.
  ///
  /// In en, this message translates to:
  /// **'Bucket Layout'**
  String get shrBucketLayout;

  /// No description provided for @shrBucketStandardReadWrite.
  ///
  /// In en, this message translates to:
  /// **'BUCKET (Standard Read/Write)'**
  String get shrBucketStandardReadWrite;

  /// No description provided for @shrDatasetReadOnlyOverlayOn.
  ///
  /// In en, this message translates to:
  /// **'DATASET (Read-Only Overlay on Existing Dataset)'**
  String get shrDatasetReadOnlyOverlayOn;

  /// No description provided for @shrExistingZfsDatasetRequired.
  ///
  /// In en, this message translates to:
  /// **'Existing ZFS Dataset (Required)'**
  String get shrExistingZfsDatasetRequired;

  /// No description provided for @shrNewZfsDatasetPathMust.
  ///
  /// In en, this message translates to:
  /// **'New ZFS Dataset Path (must not exist; blank = auto)'**
  String get shrNewZfsDatasetPathMust;

  /// No description provided for @shrBucketOwnerUsername.
  ///
  /// In en, this message translates to:
  /// **'Bucket Owner Username'**
  String get shrBucketOwnerUsername;

  /// No description provided for @shrEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get shrEnabled;

  /// No description provided for @shrNameAndUsernameAreRequired.
  ///
  /// In en, this message translates to:
  /// **'Name and username are required'**
  String get shrNameAndUsernameAreRequired;

  /// No description provided for @shrIssuedS3Key.
  ///
  /// In en, this message translates to:
  /// **'Issued S3 key \"{p0}\"'**
  String shrIssuedS3Key(String p0);

  /// No description provided for @shrIssueS3Sigv4AccessKey.
  ///
  /// In en, this message translates to:
  /// **'Issue S3 SigV4 Access Key'**
  String get shrIssueS3Sigv4AccessKey;

  /// No description provided for @shrKeyName.
  ///
  /// In en, this message translates to:
  /// **'Key Name'**
  String get shrKeyName;

  /// No description provided for @shrBoundUsername.
  ///
  /// In en, this message translates to:
  /// **'Bound Username'**
  String get shrBoundUsername;

  /// No description provided for @shrAllowManagingBucketsViaS3.
  ///
  /// In en, this message translates to:
  /// **'Allow managing buckets via S3'**
  String get shrAllowManagingBucketsViaS3;

  /// No description provided for @shrSaveYourS3SecretShown.
  ///
  /// In en, this message translates to:
  /// **'Save Your S3 Secret (Shown Once)'**
  String get shrSaveYourS3SecretShown;

  /// No description provided for @shrOnceClosedThisSecretCannot.
  ///
  /// In en, this message translates to:
  /// **'Once closed, this Secret cannot be retrieved again and is never stored by PoolDeck.'**
  String get shrOnceClosedThisSecretCannot;

  /// No description provided for @shrCopyPair.
  ///
  /// In en, this message translates to:
  /// **'Copy Pair'**
  String get shrCopyPair;

  /// No description provided for @shrIHaveSavedIt.
  ///
  /// In en, this message translates to:
  /// **'I Have Saved It'**
  String get shrIHaveSavedIt;

  /// No description provided for @shrReactorThreadsServersMustBe.
  ///
  /// In en, this message translates to:
  /// **'Reactor threads (servers) must be between 1 and 12'**
  String get shrReactorThreadsServersMustBe;

  /// No description provided for @shrSavedS3ServiceSettings.
  ///
  /// In en, this message translates to:
  /// **'Saved S3 service settings'**
  String get shrSavedS3ServiceSettings;

  /// No description provided for @shrNativeS3ServiceSettings.
  ///
  /// In en, this message translates to:
  /// **'Native S3 Service Settings'**
  String get shrNativeS3ServiceSettings;

  /// No description provided for @shrS3Region.
  ///
  /// In en, this message translates to:
  /// **'S3 Region'**
  String get shrS3Region;

  /// No description provided for @shrManagedRootDatasetEG.
  ///
  /// In en, this message translates to:
  /// **'Managed Root Dataset (e.g. tank/s3)'**
  String get shrManagedRootDatasetEG;

  /// No description provided for @shrReactorThreads112.
  ///
  /// In en, this message translates to:
  /// **'Reactor Threads (1–12)'**
  String get shrReactorThreads112;

  /// No description provided for @shrNfsExports.
  ///
  /// In en, this message translates to:
  /// **'NFS Exports'**
  String get shrNfsExports;

  /// No description provided for @shrIdealForLinuxServersProxmox.
  ///
  /// In en, this message translates to:
  /// **'Ideal for Linux servers, Proxmox hypervisors, and LAN media players.'**
  String get shrIdealForLinuxServersProxmox;

  /// No description provided for @shrNoNfsExportsConfiguredYet.
  ///
  /// In en, this message translates to:
  /// **'No NFS exports configured yet.'**
  String get shrNoNfsExportsConfiguredYet;

  /// No description provided for @shrAddNfsShare.
  ///
  /// In en, this message translates to:
  /// **'Add NFS Share'**
  String get shrAddNfsShare;

  /// No description provided for @shrBlockStorageMonitorIscsiNvme.
  ///
  /// In en, this message translates to:
  /// **'Block Storage Monitor (iSCSI & NVMe-oF)'**
  String get shrBlockStorageMonitorIscsiNvme;

  /// No description provided for @shrBlockStorageMonitorIscsi.
  ///
  /// In en, this message translates to:
  /// **'Block Storage Monitor (iSCSI)'**
  String get shrBlockStorageMonitorIscsi;

  /// No description provided for @shrActiveSessionsTargets.
  ///
  /// In en, this message translates to:
  /// **'{p0} active sessions • {p1} targets'**
  String shrActiveSessionsTargets(String p0, String p1);

  /// No description provided for @shrActive.
  ///
  /// In en, this message translates to:
  /// **'{p0} active'**
  String shrActive(String p0);

  /// No description provided for @shrIscsiTargetsExtentsSessions.
  ///
  /// In en, this message translates to:
  /// **'iSCSI: {p0} targets / {p1} extents / {p2} sessions'**
  String shrIscsiTargetsExtentsSessions(String p0, String p1, String p2);

  /// No description provided for @shrNvmeOfSubsystemsNamespacesSessions.
  ///
  /// In en, this message translates to:
  /// **'NVMe-oF: {p0} subsystems / {p1} namespaces / {p2} sessions'**
  String shrNvmeOfSubsystemsNamespacesSessions(String p0, String p1, String p2);

  /// No description provided for @shrMonitorLiveIscsiNvmeOf.
  ///
  /// In en, this message translates to:
  /// **'Monitor live iSCSI & NVMe-oF sessions here. Manage service state in System Services; configure complex SAN LUN/Portal mappings in official TrueNAS WebUI.'**
  String get shrMonitorLiveIscsiNvmeOf;

  /// No description provided for @shrManageInSystemServices.
  ///
  /// In en, this message translates to:
  /// **'Manage in System Services'**
  String get shrManageInSystemServices;

  /// No description provided for @shrUnrestrictedAnyHost.
  ///
  /// In en, this message translates to:
  /// **'Unrestricted (Any Host)'**
  String get shrUnrestrictedAnyHost;

  /// No description provided for @shrRo.
  ///
  /// In en, this message translates to:
  /// **'RO'**
  String get shrRo;

  /// No description provided for @shrRw.
  ///
  /// In en, this message translates to:
  /// **'RW'**
  String get shrRw;

  /// No description provided for @shrNfsShareDeleted.
  ///
  /// In en, this message translates to:
  /// **'NFS share deleted'**
  String get shrNfsShareDeleted;

  /// No description provided for @shrNfsShareSaved.
  ///
  /// In en, this message translates to:
  /// **'NFS share saved'**
  String get shrNfsShareSaved;

  /// No description provided for @shrEditNfsShare.
  ///
  /// In en, this message translates to:
  /// **'Edit NFS Share'**
  String get shrEditNfsShare;

  /// No description provided for @shrNewNfsShare.
  ///
  /// In en, this message translates to:
  /// **'New NFS Share'**
  String get shrNewNfsShare;

  /// No description provided for @shrConfigureExportPathAndAllowed.
  ///
  /// In en, this message translates to:
  /// **'Configure export path and allowed networks for Linux / hypervisor clients'**
  String get shrConfigureExportPathAndAllowed;

  /// No description provided for @shrExportPathMnt.
  ///
  /// In en, this message translates to:
  /// **'Export Path (/mnt/...)'**
  String get shrExportPathMnt;

  /// No description provided for @shrComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get shrComment;

  /// No description provided for @shrEGProxmoxVmStore.
  ///
  /// In en, this message translates to:
  /// **'e.g. Proxmox VM store'**
  String get shrEGProxmoxVmStore;

  /// No description provided for @shrQuickLanSubnetPresets.
  ///
  /// In en, this message translates to:
  /// **'Quick LAN Subnet Presets'**
  String get shrQuickLanSubnetPresets;

  /// No description provided for @shrAuthorizedNetworksCidr.
  ///
  /// In en, this message translates to:
  /// **'Authorized Networks (CIDR)'**
  String get shrAuthorizedNetworksCidr;

  /// No description provided for @shrAuthorizedHostsOptional.
  ///
  /// In en, this message translates to:
  /// **'Authorized Hosts (optional)'**
  String get shrAuthorizedHostsOptional;

  /// No description provided for @shrReadOnlyExport.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Export'**
  String get shrReadOnlyExport;

  /// No description provided for @shrProUserGroupMapping.
  ///
  /// In en, this message translates to:
  /// **'Pro: User/Group Mapping'**
  String get shrProUserGroupMapping;

  /// No description provided for @shrOptionalMaprootMapall.
  ///
  /// In en, this message translates to:
  /// **'Optional maproot / mapall'**
  String get shrOptionalMaprootMapall;

  /// No description provided for @shrLoadingLiveSmbStatus.
  ///
  /// In en, this message translates to:
  /// **'Loading live SMB status…'**
  String get shrLoadingLiveSmbStatus;

  /// No description provided for @shrActiveClientSOpenFile.
  ///
  /// In en, this message translates to:
  /// **'{p0} active client(s) · {p1} open file(s)'**
  String shrActiveClientSOpenFile(String p0, String p1);

  /// No description provided for @shrActiveSmbSessionsOpenFiles.
  ///
  /// In en, this message translates to:
  /// **'Active SMB Sessions & Open Files'**
  String get shrActiveSmbSessionsOpenFiles;

  /// No description provided for @shrLiveReadOnlySmbStatus.
  ///
  /// In en, this message translates to:
  /// **'Live read-only smb.status view showing active LAN mounts and open file locks.'**
  String get shrLiveReadOnlySmbStatus;

  /// No description provided for @shrConnectedClients.
  ///
  /// In en, this message translates to:
  /// **'Connected Clients ({p0})'**
  String shrConnectedClients(String p0);

  /// No description provided for @shrNoActiveSmbClientSessions.
  ///
  /// In en, this message translates to:
  /// **'No active SMB client sessions.'**
  String get shrNoActiveSmbClientSessions;

  /// No description provided for @shrCipher.
  ///
  /// In en, this message translates to:
  /// **'Cipher'**
  String get shrCipher;

  /// No description provided for @shrOpenFilesLocks.
  ///
  /// In en, this message translates to:
  /// **'Open Files / Locks ({p0})'**
  String shrOpenFilesLocks(String p0);

  /// No description provided for @shrNoOpenFileLocks.
  ///
  /// In en, this message translates to:
  /// **'No open file locks.'**
  String get shrNoOpenFileLocks;

  /// No description provided for @shrDefaultShareDefaultShare.
  ///
  /// In en, this message translates to:
  /// **'Default Share (DEFAULT_SHARE)'**
  String get shrDefaultShareDefaultShare;

  /// No description provided for @shrMacosTimeMachineTimemachineShare.
  ///
  /// In en, this message translates to:
  /// **'macOS Time Machine (TIMEMACHINE_SHARE)'**
  String get shrMacosTimeMachineTimemachineShare;

  /// No description provided for @shrMultiProtocolSmbNfs.
  ///
  /// In en, this message translates to:
  /// **'Multi-Protocol SMB+NFS'**
  String get shrMultiProtocolSmbNfs;

  /// No description provided for @shrPrivateUserDatasets.
  ///
  /// In en, this message translates to:
  /// **'Private User Datasets'**
  String get shrPrivateUserDatasets;

  /// No description provided for @shrLegacyShareSupportsGuestOk.
  ///
  /// In en, this message translates to:
  /// **'Legacy Share (supports Guest OK)'**
  String get shrLegacyShareSupportsGuestOk;

  /// No description provided for @shrSmbShareSettingsUpdated.
  ///
  /// In en, this message translates to:
  /// **'SMB share settings updated'**
  String get shrSmbShareSettingsUpdated;

  /// No description provided for @shrSmbShareAclSaved.
  ///
  /// In en, this message translates to:
  /// **'SMB Share ACL saved'**
  String get shrSmbShareAclSaved;

  /// No description provided for @shrEditSmbShare.
  ///
  /// In en, this message translates to:
  /// **'Edit SMB Share \"{p0}\"'**
  String shrEditSmbShare(String p0);

  /// No description provided for @shrProtectedDatasetEditsHereOnly.
  ///
  /// In en, this message translates to:
  /// **'Protected dataset: edits here only update SMB share parameters and never overwrite filesystem ACLs.'**
  String get shrProtectedDatasetEditsHereOnly;

  /// No description provided for @shrShareEnabled.
  ///
  /// In en, this message translates to:
  /// **'Share Enabled'**
  String get shrShareEnabled;

  /// No description provided for @shrShareName.
  ///
  /// In en, this message translates to:
  /// **'Share Name'**
  String get shrShareName;

  /// No description provided for @shrDescriptionComment.
  ///
  /// In en, this message translates to:
  /// **'Description / Comment'**
  String get shrDescriptionComment;

  /// No description provided for @shrOfficialPurposePreset.
  ///
  /// In en, this message translates to:
  /// **'Official Purpose Preset'**
  String get shrOfficialPurposePreset;

  /// No description provided for @shrEnableGlobalSmbAppleSmb2.
  ///
  /// In en, this message translates to:
  /// **'Enable global SMB Apple SMB2/3 extensions (aapl_extensions) before saving a Time Machine share.'**
  String get shrEnableGlobalSmbAppleSmb2;

  /// No description provided for @shrAppleSmb23ExtensionsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Apple SMB2/3 extensions enabled.'**
  String get shrAppleSmb23ExtensionsEnabled;

  /// No description provided for @shrEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get shrEnable;

  /// No description provided for @shrAllowGuestAccessGuestok.
  ///
  /// In en, this message translates to:
  /// **'Allow Guest Access (guestok)'**
  String get shrAllowGuestAccessGuestok;

  /// No description provided for @shrDisableToPreventUnauthenticatedLan.
  ///
  /// In en, this message translates to:
  /// **'Disable to prevent unauthenticated LAN access (recommended)'**
  String get shrDisableToPreventUnauthenticatedLan;

  /// No description provided for @shrGuestOkIsAvailableUnder.
  ///
  /// In en, this message translates to:
  /// **'Guest OK is available under the LEGACY_SHARE preset only'**
  String get shrGuestOkIsAvailableUnder;

  /// No description provided for @shrAccessBasedShareEnumerationAbe.
  ///
  /// In en, this message translates to:
  /// **'Access-Based Share Enumeration (ABE)'**
  String get shrAccessBasedShareEnumerationAbe;

  /// No description provided for @shrBrowsableToNetworkClients.
  ///
  /// In en, this message translates to:
  /// **'Browsable to Network Clients'**
  String get shrBrowsableToNetworkClients;

  /// No description provided for @shrProSmbShareAcl.
  ///
  /// In en, this message translates to:
  /// **'Pro: SMB Share ACL'**
  String get shrProSmbShareAcl;

  /// No description provided for @shrEntriesSeparateFromZfsFilesystem.
  ///
  /// In en, this message translates to:
  /// **'{p0} entries (separate from ZFS filesystem ACL)'**
  String shrEntriesSeparateFromZfsFilesystem(String p0);

  /// No description provided for @shrSaveShareAcl.
  ///
  /// In en, this message translates to:
  /// **'Save Share ACL'**
  String get shrSaveShareAcl;

  /// No description provided for @shrReviewSave.
  ///
  /// In en, this message translates to:
  /// **'Review & Save'**
  String get shrReviewSave;

  /// No description provided for @shrLoadingWebshareConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Loading WebShare configuration…'**
  String get shrLoadingWebshareConfiguration;

  /// No description provided for @shrWebshareBrowserShares.
  ///
  /// In en, this message translates to:
  /// **'WebShare Browser Shares'**
  String get shrWebshareBrowserShares;

  /// No description provided for @shrBrowserNativeFileSharingBacked.
  ///
  /// In en, this message translates to:
  /// **'Browser-native file sharing backed by TrueSearch indexing and optional AI MCP server access.'**
  String get shrBrowserNativeFileSharingBacked;

  /// No description provided for @shrTruesearchReadyIndexed.
  ///
  /// In en, this message translates to:
  /// **'TrueSearch Ready ({p0} indexed)'**
  String shrTruesearchReadyIndexed(String p0);

  /// No description provided for @shrTruesearchStopped.
  ///
  /// In en, this message translates to:
  /// **'TrueSearch Stopped'**
  String get shrTruesearchStopped;

  /// No description provided for @shrPasskey.
  ///
  /// In en, this message translates to:
  /// **'Passkey: {p0}'**
  String shrPasskey(String p0);

  /// No description provided for @shrAiMcpCreate.
  ///
  /// In en, this message translates to:
  /// **'AI MCP (Create)'**
  String get shrAiMcpCreate;

  /// No description provided for @shrAiMcpReadOnly.
  ///
  /// In en, this message translates to:
  /// **'AI MCP (Read-Only)'**
  String get shrAiMcpReadOnly;

  /// No description provided for @shrNoWebshareEntriesConfiguredYet.
  ///
  /// In en, this message translates to:
  /// **'No WebShare entries configured yet.'**
  String get shrNoWebshareEntriesConfiguredYet;

  /// No description provided for @shrHomeBase.
  ///
  /// In en, this message translates to:
  /// **'Home Base'**
  String get shrHomeBase;

  /// No description provided for @shrAddWebshare.
  ///
  /// In en, this message translates to:
  /// **'Add WebShare'**
  String get shrAddWebshare;

  /// No description provided for @shrSearchPasskeyMcp.
  ///
  /// In en, this message translates to:
  /// **'Search / Passkey / MCP'**
  String get shrSearchPasskeyMcp;

  /// No description provided for @shrOpenWebui.
  ///
  /// In en, this message translates to:
  /// **'Open WebUI'**
  String get shrOpenWebui;

  /// No description provided for @shrDeletedWebshare.
  ///
  /// In en, this message translates to:
  /// **'Deleted WebShare \"{p0}\"'**
  String shrDeletedWebshare(String p0);

  /// No description provided for @shrNameIsRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get shrNameIsRequired;

  /// No description provided for @shrPathMustStartWithMnt.
  ///
  /// In en, this message translates to:
  /// **'Path must start with /mnt/ without ..'**
  String get shrPathMustStartWithMnt;

  /// No description provided for @shrSavedWebshare.
  ///
  /// In en, this message translates to:
  /// **'Saved WebShare \"{p0}\"'**
  String shrSavedWebshare(String p0);

  /// No description provided for @shrEditWebshare.
  ///
  /// In en, this message translates to:
  /// **'Edit WebShare'**
  String get shrEditWebshare;

  /// No description provided for @shrNewWebshare.
  ///
  /// In en, this message translates to:
  /// **'New WebShare'**
  String get shrNewWebshare;

  /// No description provided for @shrZfsPathMnt.
  ///
  /// In en, this message translates to:
  /// **'ZFS Path (/mnt/...)'**
  String get shrZfsPathMnt;

  /// No description provided for @shrUserHomeBase.
  ///
  /// In en, this message translates to:
  /// **'User Home Base'**
  String get shrUserHomeBase;

  /// No description provided for @shrAtMostOneWebshareMay.
  ///
  /// In en, this message translates to:
  /// **'At most one WebShare may act as the user home base path'**
  String get shrAtMostOneWebshareMay;

  /// No description provided for @shrSavedGlobalWebshareSettings.
  ///
  /// In en, this message translates to:
  /// **'Saved global WebShare settings'**
  String get shrSavedGlobalWebshareSettings;

  /// No description provided for @shrWebshareAiMcpSettings.
  ///
  /// In en, this message translates to:
  /// **'WebShare & AI MCP Settings'**
  String get shrWebshareAiMcpSettings;

  /// No description provided for @shrEnableTruesearchIndexing.
  ///
  /// In en, this message translates to:
  /// **'Enable TrueSearch Indexing'**
  String get shrEnableTruesearchIndexing;

  /// No description provided for @shrBuildsLocalSpotlightCompatibleIndex.
  ///
  /// In en, this message translates to:
  /// **'Builds local Spotlight-compatible index across WebShare folders'**
  String get shrBuildsLocalSpotlightCompatibleIndex;

  /// No description provided for @shrPasskeyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Passkey Policy'**
  String get shrPasskeyPolicy;

  /// No description provided for @shrEnabledOptional.
  ///
  /// In en, this message translates to:
  /// **'ENABLED (Optional)'**
  String get shrEnabledOptional;

  /// No description provided for @shrRequired.
  ///
  /// In en, this message translates to:
  /// **'REQUIRED'**
  String get shrRequired;

  /// No description provided for @shrDisabled.
  ///
  /// In en, this message translates to:
  /// **'DISABLED'**
  String get shrDisabled;

  /// No description provided for @shrEnableWebshareAiMcpServer.
  ///
  /// In en, this message translates to:
  /// **'Enable WebShare AI MCP Server'**
  String get shrEnableWebshareAiMcpServer;

  /// No description provided for @shrLetsAuthorizedUsersConnectAn.
  ///
  /// In en, this message translates to:
  /// **'Lets authorized users connect an AI assistant to their WebShare files via MCP'**
  String get shrLetsAuthorizedUsersConnectAn;

  /// No description provided for @shrAllowAiAssistantToCreate.
  ///
  /// In en, this message translates to:
  /// **'Allow AI Assistant to Create New Files (Read-Only by Default)'**
  String get shrAllowAiAssistantToCreate;

  /// No description provided for @shrEvenWhenEnabledTruenasStrictly.
  ///
  /// In en, this message translates to:
  /// **'Even when enabled, TrueNAS strictly forbids overwriting, renaming, or deleting existing files'**
  String get shrEvenWhenEnabledTruenasStrictly;

  /// No description provided for @stgPoolImportedOnline.
  ///
  /// In en, this message translates to:
  /// **'Pool \"{p0}\" imported online'**
  String stgPoolImportedOnline(String p0);

  /// No description provided for @stgImportExistingZfsPool.
  ///
  /// In en, this message translates to:
  /// **'Import Existing ZFS Pool'**
  String get stgImportExistingZfsPool;

  /// No description provided for @stgScanAndImportUnmountedZfs.
  ///
  /// In en, this message translates to:
  /// **'Scan and import unmounted ZFS pools without erasing data'**
  String get stgScanAndImportUnmountedZfs;

  /// No description provided for @stgScansAttachedDrivesForExported.
  ///
  /// In en, this message translates to:
  /// **'Scans attached drives for exported/existing ZFS pools and imports them without erasing data.'**
  String get stgScansAttachedDrivesForExported;

  /// No description provided for @stgNoUnimportedZfsPoolsDetected.
  ///
  /// In en, this message translates to:
  /// **'No unimported ZFS pools detected on attached drives.'**
  String get stgNoUnimportedZfsPoolsDetected;

  /// No description provided for @stgImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get stgImport;

  /// No description provided for @stgRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get stgRescan;

  /// No description provided for @stgAttachedToPoolMirror.
  ///
  /// In en, this message translates to:
  /// **'Attached {p0} to pool \"{p1}\" mirror'**
  String stgAttachedToPoolMirror(String p0, String p1);

  /// No description provided for @stgAttachMirrorDisk.
  ///
  /// In en, this message translates to:
  /// **'Attach Mirror Disk ({p0})'**
  String stgAttachMirrorDisk(String p0);

  /// No description provided for @stgThisPoolUsesRaidzVdevs.
  ///
  /// In en, this message translates to:
  /// **'This pool uses RAIDZ vdevs; pool.attach only applies to single-disk Stripe or Mirror vdevs.'**
  String get stgThisPoolUsesRaidzVdevs;

  /// No description provided for @stgTargetDataVdev.
  ///
  /// In en, this message translates to:
  /// **'Target Data Vdev'**
  String get stgTargetDataVdev;

  /// No description provided for @stgNoUnusedDiskWithCapacity.
  ///
  /// In en, this message translates to:
  /// **'No unused disk with capacity >= {p0} available.'**
  String stgNoUnusedDiskWithCapacity(String p0);

  /// No description provided for @stgUnusedDiskCapacityVerified.
  ///
  /// In en, this message translates to:
  /// **'Unused Disk (Capacity Verified)'**
  String get stgUnusedDiskCapacityVerified;

  /// No description provided for @stgWarningAllExistingDataOn.
  ///
  /// In en, this message translates to:
  /// **'Warning: all existing data on the selected disk will be permanently wiped during mirror attach.'**
  String get stgWarningAllExistingDataOn;

  /// No description provided for @stgReviewAttach.
  ///
  /// In en, this message translates to:
  /// **'Review & Attach'**
  String get stgReviewAttach;

  /// No description provided for @stgZfsFeatureFlagsUpgradedOn.
  ///
  /// In en, this message translates to:
  /// **'ZFS feature flags upgraded on \"{p0}\"'**
  String stgZfsFeatureFlagsUpgradedOn(String p0);

  /// No description provided for @stgUpgradeZfsFeatureFlags.
  ///
  /// In en, this message translates to:
  /// **'Upgrade ZFS Feature Flags ({p0})'**
  String stgUpgradeZfsFeatureFlags(String p0);

  /// No description provided for @stgIrreversibleOneWayUpgradeOnce.
  ///
  /// In en, this message translates to:
  /// **'IRREVERSIBLE ONE-WAY UPGRADE: Once upgraded, older TrueNAS or OpenZFS versions will NOT be able to import this pool.'**
  String get stgIrreversibleOneWayUpgradeOnce;

  /// No description provided for @stgIUnderstandThisUpgradeIs.
  ///
  /// In en, this message translates to:
  /// **'I understand this upgrade is permanent and one-way'**
  String get stgIUnderstandThisUpgradeIs;

  /// No description provided for @stgReviewUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Review & Upgrade'**
  String get stgReviewUpgrade;

  /// No description provided for @stgPoolDestroyed.
  ///
  /// In en, this message translates to:
  /// **'Pool \"{p0}\" destroyed'**
  String stgPoolDestroyed(String p0);

  /// No description provided for @stgPoolExportedSafely.
  ///
  /// In en, this message translates to:
  /// **'Pool \"{p0}\" exported safely'**
  String stgPoolExportedSafely(String p0);

  /// No description provided for @stgDefaultSafeModeDestroyFalse.
  ///
  /// In en, this message translates to:
  /// **'Default safe mode (destroy=false) unmounts the pool cleanly while keeping all data on disk. Pool name confirmation is required in the next step.'**
  String get stgDefaultSafeModeDestroyFalse;

  /// No description provided for @stgDeleteShareConfigsOnThis.
  ///
  /// In en, this message translates to:
  /// **'Delete share configs on this pool (cascade)'**
  String get stgDeleteShareConfigsOnThis;

  /// No description provided for @stgRestartServicesUsingThisPool.
  ///
  /// In en, this message translates to:
  /// **'Restart services using this pool'**
  String get stgRestartServicesUsingThisPool;

  /// No description provided for @stgDestroyAllDataOnDrives.
  ///
  /// In en, this message translates to:
  /// **'Destroy all data on drives (destroy=true)'**
  String get stgDestroyAllDataOnDrives;

  /// No description provided for @stgDangerKeepOffUnlessWiping.
  ///
  /// In en, this message translates to:
  /// **'DANGER: Keep OFF unless wiping drives permanently.'**
  String get stgDangerKeepOffUnlessWiping;

  /// No description provided for @stgNextConfirmPoolName.
  ///
  /// In en, this message translates to:
  /// **'Next: Confirm Pool Name'**
  String get stgNextConfirmPoolName;

  /// No description provided for @stgPoolLifecycleOperations.
  ///
  /// In en, this message translates to:
  /// **'Pool Lifecycle Operations'**
  String get stgPoolLifecycleOperations;

  /// No description provided for @stgExpandAttachMirrorZfsUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Expand • Attach Mirror • ZFS Upgrade • Safe Export'**
  String get stgExpandAttachMirrorZfsUpgrade;

  /// No description provided for @stgZfsUpgrade.
  ///
  /// In en, this message translates to:
  /// **'ZFS Upgrade'**
  String get stgZfsUpgrade;

  /// No description provided for @stgNewOpenzfsFeatureFlagsAre.
  ///
  /// In en, this message translates to:
  /// **'New OpenZFS feature flags are available for this pool (optional, one-way upgrade).'**
  String get stgNewOpenzfsFeatureFlagsAre;

  /// No description provided for @stgPoolExpanded.
  ///
  /// In en, this message translates to:
  /// **'Pool \"{p0}\" expanded'**
  String stgPoolExpanded(String p0);

  /// No description provided for @stgExpandPool.
  ///
  /// In en, this message translates to:
  /// **'Expand Pool'**
  String get stgExpandPool;

  /// No description provided for @stgAttachMirror.
  ///
  /// In en, this message translates to:
  /// **'Attach Mirror'**
  String get stgAttachMirror;

  /// No description provided for @stgUpgradeZfs.
  ///
  /// In en, this message translates to:
  /// **'Upgrade ZFS'**
  String get stgUpgradeZfs;

  /// No description provided for @stgExportPool.
  ///
  /// In en, this message translates to:
  /// **'Export Pool'**
  String get stgExportPool;

  /// No description provided for @stgScrutinyConfiguredButUnreachableUsing.
  ///
  /// In en, this message translates to:
  /// **'Scrutiny configured but unreachable (using native telemetry)'**
  String get stgScrutinyConfiguredButUnreachableUsing;

  /// No description provided for @stgNoScrutinyInstanceDetectedLink.
  ///
  /// In en, this message translates to:
  /// **'No Scrutiny instance detected. Link a custom/LAN Scrutiny URL to view POH, 05/C5/C6 & NVMe wear.'**
  String get stgNoScrutinyInstanceDetectedLink;

  /// No description provided for @stgLinkUrl.
  ///
  /// In en, this message translates to:
  /// **'Link URL'**
  String get stgLinkUrl;

  /// No description provided for @stgPassed.
  ///
  /// In en, this message translates to:
  /// **'Passed'**
  String get stgPassed;

  /// No description provided for @stgSmartFailed.
  ///
  /// In en, this message translates to:
  /// **'SMART Failed'**
  String get stgSmartFailed;

  /// No description provided for @stgScrutinyWarn.
  ///
  /// In en, this message translates to:
  /// **'Scrutiny Warn'**
  String get stgScrutinyWarn;

  /// No description provided for @stgCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical'**
  String get stgCritical;

  /// No description provided for @stgScrutinyDeepSmart.
  ///
  /// In en, this message translates to:
  /// **'Scrutiny Deep SMART ({p0})'**
  String stgScrutinyDeepSmart(String p0);

  /// No description provided for @stgPowerOn.
  ///
  /// In en, this message translates to:
  /// **'Power-On'**
  String get stgPowerOn;

  /// No description provided for @stgPowerCycles.
  ///
  /// In en, this message translates to:
  /// **'Power Cycles'**
  String get stgPowerCycles;

  /// No description provided for @stgFirmware.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get stgFirmware;

  /// No description provided for @stgTotalWritten.
  ///
  /// In en, this message translates to:
  /// **'Total Written'**
  String get stgTotalWritten;

  /// No description provided for @stgLoadingDetailedSmartAttributes.
  ///
  /// In en, this message translates to:
  /// **'Loading detailed SMART attributes…'**
  String get stgLoadingDetailedSmartAttributes;

  /// No description provided for @stgNvmeRemainingEnduranceUsed.
  ///
  /// In en, this message translates to:
  /// **'NVMe Remaining Endurance: {p0}% ({p1}% used)'**
  String stgNvmeRemainingEnduranceUsed(String p0, String p1);

  /// No description provided for @stgAvailableSpare.
  ///
  /// In en, this message translates to:
  /// **'Available Spare'**
  String get stgAvailableSpare;

  /// No description provided for @stgMediaErrors.
  ///
  /// In en, this message translates to:
  /// **'Media Errors'**
  String get stgMediaErrors;

  /// No description provided for @stgCriticalWarn.
  ///
  /// In en, this message translates to:
  /// **'Critical Warn'**
  String get stgCriticalWarn;

  /// No description provided for @stg05Reallocated.
  ///
  /// In en, this message translates to:
  /// **'05 Reallocated'**
  String get stg05Reallocated;

  /// No description provided for @stgC5Pending.
  ///
  /// In en, this message translates to:
  /// **'C5 Pending'**
  String get stgC5Pending;

  /// No description provided for @stgC6Uncorrectable.
  ///
  /// In en, this message translates to:
  /// **'C6 Uncorrectable'**
  String get stgC6Uncorrectable;

  /// No description provided for @stgBbReportedUnc.
  ///
  /// In en, this message translates to:
  /// **'BB Reported Unc.'**
  String get stgBbReportedUnc;

  /// No description provided for @stgBcCmdTimeout.
  ///
  /// In en, this message translates to:
  /// **'BC Cmd Timeout'**
  String get stgBcCmdTimeout;

  /// No description provided for @stgFlaggedScrutinyAttributes.
  ///
  /// In en, this message translates to:
  /// **'Flagged Scrutiny Attributes ({p0})'**
  String stgFlaggedScrutinyAttributes(String p0);

  /// No description provided for @stgSourceAutoDetectedScrutinyRead.
  ///
  /// In en, this message translates to:
  /// **'Source: Auto-detected Scrutiny read-only API'**
  String get stgSourceAutoDetectedScrutinyRead;

  /// No description provided for @stgSourceCustomScrutiny.
  ///
  /// In en, this message translates to:
  /// **'Source: Custom Scrutiny ({p0})'**
  String stgSourceCustomScrutiny(String p0);

  /// No description provided for @stgConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get stgConfigure;

  /// No description provided for @stgConfigureScrutinyReadOnlyEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Configure Scrutiny Read-Only Endpoint'**
  String get stgConfigureScrutinyReadOnlyEndpoint;

  /// No description provided for @stgPooldeckAutoDiscoversScrutinyInstalled.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck auto-discovers Scrutiny installed on this TrueNAS. Enter a custom LAN or HTTPS URL below (leave blank to auto-discover):'**
  String get stgPooldeckAutoDiscoversScrutinyInstalled;

  /// No description provided for @stgScrutinyBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'Scrutiny Base URL'**
  String get stgScrutinyBaseUrl;

  /// No description provided for @stgSecurityReadOnlyGetOnly.
  ///
  /// In en, this message translates to:
  /// **'Security: Read-only GET only; HTTPS enforces TOFU pinning; plaintext HTTP restricted to LAN/Tailscale hosts.'**
  String get stgSecurityReadOnlyGetOnly;

  /// No description provided for @stgTestSave.
  ///
  /// In en, this message translates to:
  /// **'Test & Save'**
  String get stgTestSave;

  /// No description provided for @stgTriggeredNow.
  ///
  /// In en, this message translates to:
  /// **'Triggered \"{p0}\" now'**
  String stgTriggeredNow(String p0);

  /// No description provided for @stgDeletedSMAR.
  ///
  /// In en, this message translates to:
  /// **'Deleted S.M.A.R.T. schedule \"{p0}\"'**
  String stgDeletedSMAR(String p0);

  /// No description provided for @stgNoSchedulesYetShortLong.
  ///
  /// In en, this message translates to:
  /// **'No schedules yet · Short / Long / Conveyance via official Cron + smartctl'**
  String get stgNoSchedulesYetShortLong;

  /// No description provided for @stgSMART.
  ///
  /// In en, this message translates to:
  /// **'{p0} S.M.A.R.T. schedule(s) · Serial-pinned, NVMe-safe'**
  String stgSMART(String p0);

  /// No description provided for @stgScheduledSMAR.
  ///
  /// In en, this message translates to:
  /// **'Scheduled S.M.A.R.T. Disk Self-Tests'**
  String get stgScheduledSMAR;

  /// No description provided for @stgNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get stgNone;

  /// No description provided for @stgActive.
  ///
  /// In en, this message translates to:
  /// **'{p0} active'**
  String stgActive(String p0);

  /// No description provided for @stgSchedulesShortLongAndConveyance.
  ///
  /// In en, this message translates to:
  /// **'Schedules Short, Long, and Conveyance smartctl self-tests pinned by drive serial via official TrueNAS Cron Jobs.'**
  String get stgSchedulesShortLongAndConveyance;

  /// No description provided for @stgLockedApiDrift.
  ///
  /// In en, this message translates to:
  /// **'Locked (API Drift)'**
  String get stgLockedApiDrift;

  /// No description provided for @stgAddSMAR.
  ///
  /// In en, this message translates to:
  /// **'Add S.M.A.R.T. Test'**
  String get stgAddSMAR;

  /// No description provided for @stgInstallScrutinyForHistory.
  ///
  /// In en, this message translates to:
  /// **'Install Scrutiny for History'**
  String get stgInstallScrutinyForHistory;

  /// No description provided for @stgScrutinyLinked.
  ///
  /// In en, this message translates to:
  /// **'Scrutiny Linked ({p0})'**
  String stgScrutinyLinked(String p0);

  /// No description provided for @stgLinkScrutinyUrl.
  ///
  /// In en, this message translates to:
  /// **'Link Scrutiny URL'**
  String get stgLinkScrutinyUrl;

  /// No description provided for @stgNoticeBreakingCronjobSchemaDrift.
  ///
  /// In en, this message translates to:
  /// **'Notice: Breaking cronjob.* schema drift detected on this TrueNAS version; write buttons are automatically locked.'**
  String get stgNoticeBreakingCronjobSchemaDrift;

  /// No description provided for @stgRecommendedScheduleAWeeklyShort.
  ///
  /// In en, this message translates to:
  /// **'Recommended: schedule a weekly Short test and a monthly Long test (offset from ZFS Scrub), plus Conveyance for newly shipped HDDs.'**
  String get stgRecommendedScheduleAWeeklyShort;

  /// No description provided for @stgSystemCronTask.
  ///
  /// In en, this message translates to:
  /// **'System Cron Task'**
  String get stgSystemCronTask;

  /// No description provided for @stgRunNow.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get stgRunNow;

  /// No description provided for @stgPleaseSelectAtLeast1.
  ///
  /// In en, this message translates to:
  /// **'Please select at least 1 target drive.'**
  String get stgPleaseSelectAtLeast1;

  /// No description provided for @stgSavedSMAR.
  ///
  /// In en, this message translates to:
  /// **'Saved S.M.A.R.T. schedule ({p0})'**
  String stgSavedSMAR(String p0);

  /// No description provided for @stgScheduleSMAR.
  ///
  /// In en, this message translates to:
  /// **'Schedule S.M.A.R.T. Disk Test'**
  String get stgScheduleSMAR;

  /// No description provided for @stgEditSMAR.
  ///
  /// In en, this message translates to:
  /// **'Edit S.M.A.R.T. Disk Test'**
  String get stgEditSMAR;

  /// No description provided for @stgPoweredByOfficialTruenasCron.
  ///
  /// In en, this message translates to:
  /// **'Powered by official TrueNAS Cron Jobs + smartctl with serial pinning'**
  String get stgPoweredByOfficialTruenasCron;

  /// No description provided for @stgSelfTestMode.
  ///
  /// In en, this message translates to:
  /// **'Self-Test Mode'**
  String get stgSelfTestMode;

  /// No description provided for @stgTargetDrives.
  ///
  /// In en, this message translates to:
  /// **'Target Drives'**
  String get stgTargetDrives;

  /// No description provided for @stgNoPhysicalDisksAvailable.
  ///
  /// In en, this message translates to:
  /// **'No physical disks available.'**
  String get stgNoPhysicalDisksAvailable;

  /// No description provided for @stgNvmeDoesNotSupportConveyance.
  ///
  /// In en, this message translates to:
  /// **'NVMe does not support Conveyance (auto-skipped)'**
  String get stgNvmeDoesNotSupportConveyance;

  /// No description provided for @stgCustomLabelOptional.
  ///
  /// In en, this message translates to:
  /// **'Custom Label (optional)'**
  String get stgCustomLabelOptional;

  /// No description provided for @stgEGWeeklyDataPool.
  ///
  /// In en, this message translates to:
  /// **'e.g. Weekly data pool check'**
  String get stgEGWeeklyDataPool;

  /// No description provided for @stgWeeklySun0200.
  ///
  /// In en, this message translates to:
  /// **'Weekly Sun 02:00'**
  String get stgWeeklySun0200;

  /// No description provided for @stgMonthly15th0300.
  ///
  /// In en, this message translates to:
  /// **'Monthly 15th 03:00'**
  String get stgMonthly15th0300;

  /// No description provided for @stgEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get stgEnabled;

  /// No description provided for @stgHideStdoutAvoidMailNoise.
  ///
  /// In en, this message translates to:
  /// **'Hide stdout (avoid mail noise)'**
  String get stgHideStdoutAvoidMailNoise;

  /// No description provided for @stgTransparentCommandPreview.
  ///
  /// In en, this message translates to:
  /// **'Transparent Command Preview'**
  String get stgTransparentCommandPreview;

  /// No description provided for @stgPreviewSaveSchedule.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save Schedule'**
  String get stgPreviewSaveSchedule;

  /// No description provided for @stgEncryptedLocked.
  ///
  /// In en, this message translates to:
  /// **'Encrypted (Locked)'**
  String get stgEncryptedLocked;

  /// No description provided for @stgEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted'**
  String get stgEncrypted;

  /// No description provided for @stgShareS.
  ///
  /// In en, this message translates to:
  /// **'{p0} share(s)'**
  String stgShareS(String p0);

  /// No description provided for @stgChildRen.
  ///
  /// In en, this message translates to:
  /// **'{p0} child(ren)'**
  String stgChildRen(String p0);

  /// No description provided for @stgUnlockDataset.
  ///
  /// In en, this message translates to:
  /// **'Unlock Dataset'**
  String get stgUnlockDataset;

  /// No description provided for @stgLockDataset.
  ///
  /// In en, this message translates to:
  /// **'Lock Dataset'**
  String get stgLockDataset;

  /// No description provided for @stgBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get stgBrowse;

  /// No description provided for @stgSnapshots.
  ///
  /// In en, this message translates to:
  /// **'Snapshots'**
  String get stgSnapshots;

  /// No description provided for @stgProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get stgProperties;

  /// No description provided for @stgZfsDatasets.
  ///
  /// In en, this message translates to:
  /// **'ZFS Datasets ({p0})'**
  String stgZfsDatasets(String p0);

  /// No description provided for @stgManageQuotasCompressionEncryptedUnlock.
  ///
  /// In en, this message translates to:
  /// **'Manage quotas, compression, encrypted unlock/lock, and nested ZFS datasets'**
  String get stgManageQuotasCompressionEncryptedUnlock;

  /// No description provided for @stgNewSpaceDataset.
  ///
  /// In en, this message translates to:
  /// **'New Space / Dataset'**
  String get stgNewSpaceDataset;

  /// No description provided for @stgNoUserDatasetsFoundOn.
  ///
  /// In en, this message translates to:
  /// **'No user datasets found on active pools.'**
  String get stgNoUserDatasetsFoundOn;

  /// No description provided for @stgIxAppsSystemReadOnly.
  ///
  /// In en, this message translates to:
  /// **'ix-apps / .system (read-only protected)'**
  String get stgIxAppsSystemReadOnly;

  /// No description provided for @stgNoZvolBlockVolumesPresent.
  ///
  /// In en, this message translates to:
  /// **'No ZVOL block volumes present (typically created for VM disks or iSCSI extents).'**
  String get stgNoZvolBlockVolumesPresent;

  /// No description provided for @virtStartedLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Started LXC container \"{p0}\"'**
  String virtStartedLxcContainer(String p0);

  /// No description provided for @virtStoppedLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Stopped LXC container \"{p0}\"'**
  String virtStoppedLxcContainer(String p0);

  /// No description provided for @virtSafeDefaultKeepsRecursiveFalse.
  ///
  /// In en, this message translates to:
  /// **'Safe default keeps recursive=false: deletion is refused if child datasets or snapshots exist.'**
  String get virtSafeDefaultKeepsRecursiveFalse;

  /// No description provided for @virtForceStopIfStillRunning.
  ///
  /// In en, this message translates to:
  /// **'Force stop if still running (force)'**
  String get virtForceStopIfStillRunning;

  /// No description provided for @virtAlsoPermanentlyDestroyChildDatasets.
  ///
  /// In en, this message translates to:
  /// **'Also permanently destroy child datasets, snapshots & clones (recursive)'**
  String get virtAlsoPermanentlyDestroyChildDatasets;

  /// No description provided for @virtContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get virtContinue;

  /// No description provided for @virtDeletedLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Deleted LXC container \"{p0}\"'**
  String virtDeletedLxcContainer(String p0);

  /// No description provided for @virtLxcSystemContainers.
  ///
  /// In en, this message translates to:
  /// **'LXC System Containers'**
  String get virtLxcSystemContainers;

  /// No description provided for @virtGlobalLxcSettings.
  ///
  /// In en, this message translates to:
  /// **'Global LXC Settings'**
  String get virtGlobalLxcSettings;

  /// No description provided for @virtDeployImageInWebui.
  ///
  /// In en, this message translates to:
  /// **'Deploy Image in WebUI'**
  String get virtDeployImageInWebui;

  /// No description provided for @virtNoLxcSystemContainersOn.
  ///
  /// In en, this message translates to:
  /// **'No LXC system containers on this TrueNAS host yet.'**
  String get virtNoLxcSystemContainersOn;

  /// No description provided for @virtUnlimitedRam.
  ///
  /// In en, this message translates to:
  /// **'Unlimited RAM'**
  String get virtUnlimitedRam;

  /// No description provided for @virtForceKill.
  ///
  /// In en, this message translates to:
  /// **'Force Kill'**
  String get virtForceKill;

  /// No description provided for @virtEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get virtEdit;

  /// No description provided for @virtMemoryCapMustBeAn.
  ///
  /// In en, this message translates to:
  /// **'Memory cap must be an integer >= 20 MiB (or blank for unlimited)'**
  String get virtMemoryCapMustBeAn;

  /// No description provided for @virtShutdownTimeoutMustBeBetween.
  ///
  /// In en, this message translates to:
  /// **'Shutdown timeout must be between 5 and 300 seconds'**
  String get virtShutdownTimeoutMustBeBetween;

  /// No description provided for @virtUpdatedContainer.
  ///
  /// In en, this message translates to:
  /// **'Updated container \"{p0}\"'**
  String virtUpdatedContainer(String p0);

  /// No description provided for @virtEditLxcContainer.
  ///
  /// In en, this message translates to:
  /// **'Edit LXC Container · {p0}'**
  String virtEditLxcContainer(String p0);

  /// No description provided for @virtDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get virtDescription;

  /// No description provided for @virtMemoryLimitMibBlankUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Memory Limit (MiB, blank = unlimited)'**
  String get virtMemoryLimitMibBlankUnlimited;

  /// No description provided for @virtCpuSetOptionalEG.
  ///
  /// In en, this message translates to:
  /// **'CPU Set (optional, e.g. 0-3)'**
  String get virtCpuSetOptionalEG;

  /// No description provided for @virtShutdownTimeout5300s.
  ///
  /// In en, this message translates to:
  /// **'Shutdown Timeout (5–300s)'**
  String get virtShutdownTimeout5300s;

  /// No description provided for @virtAutostartOnBoot.
  ///
  /// In en, this message translates to:
  /// **'Autostart on Boot'**
  String get virtAutostartOnBoot;

  /// No description provided for @virtUpdatedGlobalLxcSettings.
  ///
  /// In en, this message translates to:
  /// **'Updated global LXC settings'**
  String get virtUpdatedGlobalLxcSettings;

  /// No description provided for @virtPreferredPool.
  ///
  /// In en, this message translates to:
  /// **'Preferred Pool'**
  String get virtPreferredPool;

  /// No description provided for @virtUnset.
  ///
  /// In en, this message translates to:
  /// **'Unset'**
  String get virtUnset;

  /// No description provided for @virtDefaultBridge.
  ///
  /// In en, this message translates to:
  /// **'Default Bridge'**
  String get virtDefaultBridge;

  /// No description provided for @virtAutoUnset.
  ///
  /// In en, this message translates to:
  /// **'Auto / Unset'**
  String get virtAutoUnset;

  /// No description provided for @virtIpv4BridgeCidr.
  ///
  /// In en, this message translates to:
  /// **'IPv4 Bridge CIDR'**
  String get virtIpv4BridgeCidr;

  /// No description provided for @virtIpv6BridgeCidr.
  ///
  /// In en, this message translates to:
  /// **'IPv6 Bridge CIDR'**
  String get virtIpv6BridgeCidr;

  /// No description provided for @virtSentCommandTo.
  ///
  /// In en, this message translates to:
  /// **'Sent \"{p0}\" command to \"{p1}\"'**
  String virtSentCommandTo(String p0, String p1);

  /// No description provided for @virtWebConsoleUnavailableFor.
  ///
  /// In en, this message translates to:
  /// **'Web console unavailable for \"{p0}\": {p1}'**
  String virtWebConsoleUnavailableFor(String p0, String p1);

  /// No description provided for @virtNoLiveNovncWebConsole.
  ///
  /// In en, this message translates to:
  /// **'No live noVNC web console URL available for \"{p0}\".'**
  String virtNoLiveNovncWebConsole(String p0);

  /// No description provided for @virtOpenedNovncConsoleFor.
  ///
  /// In en, this message translates to:
  /// **'Opened noVNC console for \"{p0}\"'**
  String virtOpenedNovncConsoleFor(String p0);

  /// No description provided for @virtCouldNotOpenBrowserAutomatically.
  ///
  /// In en, this message translates to:
  /// **'Could not open browser automatically: {p0}'**
  String virtCouldNotOpenBrowserAutomatically(String p0);

  /// No description provided for @virtCopyUrl.
  ///
  /// In en, this message translates to:
  /// **'Copy URL'**
  String get virtCopyUrl;

  /// No description provided for @virtClonedVmAs.
  ///
  /// In en, this message translates to:
  /// **'Cloned VM as \"{p0}\"'**
  String virtClonedVmAs(String p0);

  /// No description provided for @virtAlsoPermanentlyDestroyAttachedZvol.
  ///
  /// In en, this message translates to:
  /// **'Also permanently destroy attached ZVOL disks (kept safe by default)'**
  String get virtAlsoPermanentlyDestroyAttachedZvol;

  /// No description provided for @virtDeletedVm.
  ///
  /// In en, this message translates to:
  /// **'Deleted VM \"{p0}\"'**
  String virtDeletedVm(String p0);

  /// No description provided for @virtKvmReady.
  ///
  /// In en, this message translates to:
  /// **'KVM Ready'**
  String get virtKvmReady;

  /// No description provided for @virtKvmUnavailable.
  ///
  /// In en, this message translates to:
  /// **'KVM Unavailable'**
  String get virtKvmUnavailable;

  /// No description provided for @virtFreeRamGib.
  ///
  /// In en, this message translates to:
  /// **'Free RAM {p0} GiB'**
  String virtFreeRamGib(String p0);

  /// No description provided for @virtRunning.
  ///
  /// In en, this message translates to:
  /// **'Running {p0} / {p1}'**
  String virtRunning(String p0, String p1);

  /// No description provided for @virtNewVm.
  ///
  /// In en, this message translates to:
  /// **'New VM'**
  String get virtNewVm;

  /// No description provided for @virtNoKvmVirtualMachinesYet.
  ///
  /// In en, this message translates to:
  /// **'No KVM virtual machines yet'**
  String get virtNoKvmVirtualMachinesYet;

  /// No description provided for @virtDeployHomeAssistantUbuntuWindows.
  ///
  /// In en, this message translates to:
  /// **'Deploy Home Assistant, Ubuntu, Windows 11, or OpenWrt with guided presets and noVNC console.'**
  String get virtDeployHomeAssistantUbuntuWindows;

  /// No description provided for @virtIncusInstancesReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Incus Instances (Read-Only)'**
  String get virtIncusInstancesReadOnly;

  /// No description provided for @virtExperimentalInstanceSStrictlyRead.
  ///
  /// In en, this message translates to:
  /// **'{p0} experimental instance(s) · strictly read-only'**
  String virtExperimentalInstanceSStrictlyRead(String p0);

  /// No description provided for @virtReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-Only'**
  String get virtReadOnly;

  /// No description provided for @virtIncusInstancesOnThisTruenas.
  ///
  /// In en, this message translates to:
  /// **'Incus instances on this TrueNAS host are experimental and shown in read-only mode.'**
  String get virtIncusInstancesOnThisTruenas;

  /// No description provided for @virtNoIncusInstancesDetectedOn.
  ///
  /// In en, this message translates to:
  /// **'No Incus instances detected on this NAS.'**
  String get virtNoIncusInstancesDetectedOn;

  /// No description provided for @virtStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get virtStopped;

  /// No description provided for @virtError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get virtError;

  /// No description provided for @virtAutostart.
  ///
  /// In en, this message translates to:
  /// **' · Autostart'**
  String get virtAutostart;

  /// No description provided for @virtWebConsoleNovnc.
  ///
  /// In en, this message translates to:
  /// **'Web Console (noVNC)'**
  String get virtWebConsoleNovnc;

  /// No description provided for @virtShutdown.
  ///
  /// In en, this message translates to:
  /// **'Shutdown'**
  String get virtShutdown;

  /// No description provided for @virtStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get virtStart;

  /// No description provided for @virtPowerOff.
  ///
  /// In en, this message translates to:
  /// **'Power Off'**
  String get virtPowerOff;

  /// No description provided for @virtDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices ({p0})'**
  String virtDevices(String p0);

  /// No description provided for @virtAttachedVirtualHardware.
  ///
  /// In en, this message translates to:
  /// **'Attached Virtual Hardware'**
  String get virtAttachedVirtualHardware;

  /// No description provided for @virtNewVmName.
  ///
  /// In en, this message translates to:
  /// **'New VM Name'**
  String get virtNewVmName;

  /// No description provided for @virtMacGenerationFailed.
  ///
  /// In en, this message translates to:
  /// **'MAC generation failed: {p0}'**
  String virtMacGenerationFailed(String p0);

  /// No description provided for @virtVmCreatedWithDeviceS.
  ///
  /// In en, this message translates to:
  /// **'VM \"{p0}\" created with {p1} device(s)'**
  String virtVmCreatedWithDeviceS(String p0, String p1);

  /// No description provided for @virtCreateKvmVirtualMachine.
  ///
  /// In en, this message translates to:
  /// **'Create KVM Virtual Machine'**
  String get virtCreateKvmVirtualMachine;

  /// No description provided for @virtStartFromAPlainLanguage.
  ///
  /// In en, this message translates to:
  /// **'Start from a plain-language preset or fine-tune virtual hardware'**
  String get virtStartFromAPlainLanguage;

  /// No description provided for @virtQuickOsPresets.
  ///
  /// In en, this message translates to:
  /// **'Quick OS Presets'**
  String get virtQuickOsPresets;

  /// No description provided for @virtVmName.
  ///
  /// In en, this message translates to:
  /// **'VM Name'**
  String get virtVmName;

  /// No description provided for @virtPleaseEnterAVmName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a VM name'**
  String get virtPleaseEnterAVmName;

  /// No description provided for @virtLettersDigitsHyphensAndUnderscores.
  ///
  /// In en, this message translates to:
  /// **'Letters, digits, hyphens, and underscores only'**
  String get virtLettersDigitsHyphensAndUnderscores;

  /// No description provided for @virtDescriptionOptional.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get virtDescriptionOptional;

  /// No description provided for @virtVcpus.
  ///
  /// In en, this message translates to:
  /// **'vCPUs'**
  String get virtVcpus;

  /// No description provided for @virtMin1.
  ///
  /// In en, this message translates to:
  /// **'Min 1'**
  String get virtMin1;

  /// No description provided for @virtCores.
  ///
  /// In en, this message translates to:
  /// **'Cores'**
  String get virtCores;

  /// No description provided for @virtMax.
  ///
  /// In en, this message translates to:
  /// **'Max {p0}'**
  String virtMax(String p0);

  /// No description provided for @virtThreads.
  ///
  /// In en, this message translates to:
  /// **'Threads'**
  String get virtThreads;

  /// No description provided for @virtMemoryMib.
  ///
  /// In en, this message translates to:
  /// **'Memory (MiB)'**
  String get virtMemoryMib;

  /// No description provided for @virtHostAvailableRamGibMib.
  ///
  /// In en, this message translates to:
  /// **'Host available RAM: ~{p0} GiB ({p1} MiB)'**
  String virtHostAvailableRamGibMib(String p0, String p1);

  /// No description provided for @virtMinimum256Mib.
  ///
  /// In en, this message translates to:
  /// **'Minimum 256 MiB'**
  String get virtMinimum256Mib;

  /// No description provided for @virtExceedsHostAvailableRamMib.
  ///
  /// In en, this message translates to:
  /// **'Exceeds host available RAM ({p0} MiB)'**
  String virtExceedsHostAvailableRamMib(String p0);

  /// No description provided for @virtBootloader.
  ///
  /// In en, this message translates to:
  /// **'Bootloader'**
  String get virtBootloader;

  /// No description provided for @virtStartAutomaticallyOnNasBoot.
  ///
  /// In en, this message translates to:
  /// **'Start automatically on NAS boot'**
  String get virtStartAutomaticallyOnNasBoot;

  /// No description provided for @virtInitialVirtualHardware.
  ///
  /// In en, this message translates to:
  /// **'Initial Virtual Hardware'**
  String get virtInitialVirtualHardware;

  /// No description provided for @virtAttachExistingZvolDiskOptional.
  ///
  /// In en, this message translates to:
  /// **'Attach existing ZVOL disk (optional)'**
  String get virtAttachExistingZvolDiskOptional;

  /// No description provided for @virtNoneForNowAttachLater.
  ///
  /// In en, this message translates to:
  /// **'None for now (attach later)'**
  String get virtNoneForNowAttachLater;

  /// No description provided for @virtInstallationIsoPathOptional.
  ///
  /// In en, this message translates to:
  /// **'Installation ISO path (optional)'**
  String get virtInstallationIsoPathOptional;

  /// No description provided for @virtAttachVirtioNetworkAdapter.
  ///
  /// In en, this message translates to:
  /// **'Attach VirtIO Network Adapter'**
  String get virtAttachVirtioNetworkAdapter;

  /// No description provided for @virtAttachToHostNicBridge.
  ///
  /// In en, this message translates to:
  /// **'Attach to host NIC / Bridge'**
  String get virtAttachToHostNicBridge;

  /// No description provided for @virtRecommendedAttachToBr0Bridge.
  ///
  /// In en, this message translates to:
  /// **'Recommended: attach to br0 bridge for VM-to-host communication'**
  String get virtRecommendedAttachToBr0Bridge;

  /// No description provided for @virtMacAddressAutoIfEmpty.
  ///
  /// In en, this message translates to:
  /// **'MAC Address (auto if empty)'**
  String get virtMacAddressAutoIfEmpty;

  /// No description provided for @virtRandom.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get virtRandom;

  /// No description provided for @virtAttachNovncWebDisplayDevice.
  ///
  /// In en, this message translates to:
  /// **'Attach noVNC Web Display Device'**
  String get virtAttachNovncWebDisplayDevice;

  /// No description provided for @virtAllowsOpeningTheLiveWeb.
  ///
  /// In en, this message translates to:
  /// **'Allows opening the live web console directly from PoolDeck'**
  String get virtAllowsOpeningTheLiveWeb;

  /// No description provided for @virtPreviewCreateVm.
  ///
  /// In en, this message translates to:
  /// **'Preview & Create VM'**
  String get virtPreviewCreateVm;

  /// No description provided for @virtVmUpdated.
  ///
  /// In en, this message translates to:
  /// **'VM \"{p0}\" updated'**
  String virtVmUpdated(String p0);

  /// No description provided for @virtEditVirtualMachine.
  ///
  /// In en, this message translates to:
  /// **'Edit Virtual Machine'**
  String get virtEditVirtualMachine;

  /// No description provided for @virtVmDeviceSaved.
  ///
  /// In en, this message translates to:
  /// **'VM device saved'**
  String get virtVmDeviceSaved;

  /// No description provided for @virtDetached.
  ///
  /// In en, this message translates to:
  /// **'Detached {p0}'**
  String virtDetached(String p0);

  /// No description provided for @virtVmHardwareDevices.
  ///
  /// In en, this message translates to:
  /// **'VM Hardware Devices'**
  String get virtVmHardwareDevices;

  /// No description provided for @virtNoVirtualDevicesAttachedYet.
  ///
  /// In en, this message translates to:
  /// **'No virtual devices attached yet.'**
  String get virtNoVirtualDevicesAttachedYet;

  /// No description provided for @virtRemoveDevice.
  ///
  /// In en, this message translates to:
  /// **'Remove device'**
  String get virtRemoveDevice;

  /// No description provided for @virtAttachNewDevice.
  ///
  /// In en, this message translates to:
  /// **'Attach New Device'**
  String get virtAttachNewDevice;

  /// No description provided for @virtAttachDevice.
  ///
  /// In en, this message translates to:
  /// **'Attach Device'**
  String get virtAttachDevice;

  /// No description provided for @virtEditDevice.
  ///
  /// In en, this message translates to:
  /// **'Edit Device #{p0}'**
  String virtEditDevice(String p0);

  /// No description provided for @virtDeviceType.
  ///
  /// In en, this message translates to:
  /// **'Device Type'**
  String get virtDeviceType;

  /// No description provided for @virtSelectZvolDisk.
  ///
  /// In en, this message translates to:
  /// **'Select ZVOL Disk'**
  String get virtSelectZvolDisk;

  /// No description provided for @virtDiskPath.
  ///
  /// In en, this message translates to:
  /// **'Disk Path'**
  String get virtDiskPath;

  /// No description provided for @virtIsoImagePath.
  ///
  /// In en, this message translates to:
  /// **'ISO Image Path'**
  String get virtIsoImagePath;

  /// No description provided for @virtHostNicBridge.
  ///
  /// In en, this message translates to:
  /// **'Host NIC / Bridge'**
  String get virtHostNicBridge;

  /// No description provided for @virtMacAddress.
  ///
  /// In en, this message translates to:
  /// **'MAC Address'**
  String get virtMacAddress;

  /// No description provided for @virtEnableNovncWeb.
  ///
  /// In en, this message translates to:
  /// **'Enable noVNC Web'**
  String get virtEnableNovncWeb;

  /// No description provided for @virtPreviewSaveDevice.
  ///
  /// In en, this message translates to:
  /// **'Preview & Save Device'**
  String get virtPreviewSaveDevice;

  /// No description provided for @langOptionChinese.
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get langOptionChinese;

  /// No description provided for @uptimeDaysHours.
  ///
  /// In en, this message translates to:
  /// **'{p0}d {p1}h'**
  String uptimeDaysHours(String p0, String p1);

  /// No description provided for @uptimeHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{p0}h {p1}m'**
  String uptimeHoursMinutes(String p0, String p1);

  /// No description provided for @uptimeMinutesOnly.
  ///
  /// In en, this message translates to:
  /// **'{p0}m'**
  String uptimeMinutesOnly(String p0);

  /// No description provided for @refreshBadge5s.
  ///
  /// In en, this message translates to:
  /// **'5s Auto'**
  String get refreshBadge5s;

  /// No description provided for @refreshBadge15s.
  ///
  /// In en, this message translates to:
  /// **'15s Auto'**
  String get refreshBadge15s;

  /// No description provided for @refreshBadge30s.
  ///
  /// In en, this message translates to:
  /// **'30s Auto'**
  String get refreshBadge30s;

  /// No description provided for @refreshBadge60s.
  ///
  /// In en, this message translates to:
  /// **'60s Auto'**
  String get refreshBadge60s;

  /// No description provided for @refreshBadgeManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get refreshBadgeManual;

  /// No description provided for @refreshTitle5s.
  ///
  /// In en, this message translates to:
  /// **'Real-Time (5s pulse / 30s full)'**
  String get refreshTitle5s;

  /// No description provided for @refreshTitle15s.
  ///
  /// In en, this message translates to:
  /// **'Balanced (15s pulse / 60s full, Recommended)'**
  String get refreshTitle15s;

  /// No description provided for @refreshTitle30s.
  ///
  /// In en, this message translates to:
  /// **'Eco (30s pulse / 2m full)'**
  String get refreshTitle30s;

  /// No description provided for @refreshTitle60s.
  ///
  /// In en, this message translates to:
  /// **'Low Power (60s pulse / 5m full)'**
  String get refreshTitle60s;

  /// No description provided for @refreshTitleManual.
  ///
  /// In en, this message translates to:
  /// **'Manual Only (Live alert push stays on)'**
  String get refreshTitleManual;

  /// No description provided for @catLabelMedia.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get catLabelMedia;

  /// No description provided for @catLabelPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get catLabelPhotos;

  /// No description provided for @catLabelPhotography.
  ///
  /// In en, this message translates to:
  /// **'Photography'**
  String get catLabelPhotography;

  /// No description provided for @catLabelStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get catLabelStorage;

  /// No description provided for @catLabelDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get catLabelDownloads;

  /// No description provided for @catLabelNetworking.
  ///
  /// In en, this message translates to:
  /// **'Networking'**
  String get catLabelNetworking;

  /// No description provided for @catLabelNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get catLabelNetwork;

  /// No description provided for @catLabelSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get catLabelSecurity;

  /// No description provided for @catLabelAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get catLabelAuth;

  /// No description provided for @catLabelHomeAuto.
  ///
  /// In en, this message translates to:
  /// **'Home Automation'**
  String get catLabelHomeAuto;

  /// No description provided for @catLabelHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get catLabelHome;

  /// No description provided for @catLabelProductivity.
  ///
  /// In en, this message translates to:
  /// **'Productivity'**
  String get catLabelProductivity;

  /// No description provided for @catLabelAi.
  ///
  /// In en, this message translates to:
  /// **'AI & ML'**
  String get catLabelAi;

  /// No description provided for @catLabelDatabases.
  ///
  /// In en, this message translates to:
  /// **'Databases'**
  String get catLabelDatabases;

  /// No description provided for @catLabelDatabase.
  ///
  /// In en, this message translates to:
  /// **'Database'**
  String get catLabelDatabase;

  /// No description provided for @catLabelMonitoring.
  ///
  /// In en, this message translates to:
  /// **'Monitoring'**
  String get catLabelMonitoring;

  /// No description provided for @catLabelCameras.
  ///
  /// In en, this message translates to:
  /// **'Cameras'**
  String get catLabelCameras;

  /// No description provided for @catLabelFinancial.
  ///
  /// In en, this message translates to:
  /// **'Financial'**
  String get catLabelFinancial;

  /// No description provided for @catLabelFinance.
  ///
  /// In en, this message translates to:
  /// **'Finance'**
  String get catLabelFinance;

  /// No description provided for @catLabelDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get catLabelDeveloper;

  /// No description provided for @catLabelDevelopment.
  ///
  /// In en, this message translates to:
  /// **'Development'**
  String get catLabelDevelopment;

  /// No description provided for @catLabelGames.
  ///
  /// In en, this message translates to:
  /// **'Games'**
  String get catLabelGames;

  /// No description provided for @catLabelGaming.
  ///
  /// In en, this message translates to:
  /// **'Gaming'**
  String get catLabelGaming;

  /// No description provided for @catLabelBooks.
  ///
  /// In en, this message translates to:
  /// **'Books'**
  String get catLabelBooks;

  /// No description provided for @catLabelMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get catLabelMusic;

  /// No description provided for @catLabelCommunication.
  ///
  /// In en, this message translates to:
  /// **'Communication'**
  String get catLabelCommunication;

  /// No description provided for @catLabelTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get catLabelTools;

  /// No description provided for @catLabelUtilities.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get catLabelUtilities;

  /// No description provided for @catLabelWeb.
  ///
  /// In en, this message translates to:
  /// **'Web'**
  String get catLabelWeb;

  /// No description provided for @catLabelCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud'**
  String get catLabelCloud;

  /// No description provided for @catLabelAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Analytics'**
  String get catLabelAnalytics;

  /// No description provided for @catLabelEducation.
  ///
  /// In en, this message translates to:
  /// **'Education'**
  String get catLabelEducation;

  /// No description provided for @catLabelCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get catLabelCustom;

  /// No description provided for @catLabelFitness.
  ///
  /// In en, this message translates to:
  /// **'Fitness'**
  String get catLabelFitness;

  /// No description provided for @catLabelHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get catLabelHealth;

  /// No description provided for @catLabelManagement.
  ///
  /// In en, this message translates to:
  /// **'Management'**
  String get catLabelManagement;

  /// No description provided for @catLabelSocial.
  ///
  /// In en, this message translates to:
  /// **'Social'**
  String get catLabelSocial;

  /// No description provided for @catLabelOthers.
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get catLabelOthers;

  /// No description provided for @catLabelFallback.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get catLabelFallback;

  /// No description provided for @signpostNotificationsPro.
  ///
  /// In en, this message translates to:
  /// **'Need raw SMTP tuning, Telegram/Slack/Webhook channels, or per-class alert muting?'**
  String get signpostNotificationsPro;

  /// No description provided for @signpostSecurityPro.
  ///
  /// In en, this message translates to:
  /// **'Need ACME DNS-01, Static IP/Bridge, NTP, API Keys, or Boot Environments?'**
  String get signpostSecurityPro;

  /// No description provided for @signpostProtectionPro.
  ///
  /// In en, this message translates to:
  /// **'Need Restic deduplicated vaults, ZFS Replication, Rsync, or SSH Keychain?'**
  String get signpostProtectionPro;

  /// No description provided for @signpostStoragePro.
  ///
  /// In en, this message translates to:
  /// **'Need ZFS datasets/ZVOLs or custom S.M.A.R.T. self-test schedules?'**
  String get signpostStoragePro;

  /// No description provided for @signpostSpacesPro.
  ///
  /// In en, this message translates to:
  /// **'Need ZFS dataset tree, encrypted unlock, NFS/iSCSI block targets, or Linux group GIDs?'**
  String get signpostSpacesPro;

  /// No description provided for @signpostMobileOpsPro.
  ///
  /// In en, this message translates to:
  /// **'Need System Services, Cron/Boot Envs, API Keys, or API Diagnostics?'**
  String get signpostMobileOpsPro;

  /// No description provided for @signpostAppsPro.
  ///
  /// In en, this message translates to:
  /// **'Need KVM Virtual Machines, custom Docker Compose import, or 3rd-party community stores?'**
  String get signpostAppsPro;

  /// No description provided for @svcTitleSmb.
  ///
  /// In en, this message translates to:
  /// **'SMB File Sharing'**
  String get svcTitleSmb;

  /// No description provided for @svcDescSmb.
  ///
  /// In en, this message translates to:
  /// **'Windows / macOS / mobile LAN file sharing'**
  String get svcDescSmb;

  /// No description provided for @svcTitleSsh.
  ///
  /// In en, this message translates to:
  /// **'SSH Terminal'**
  String get svcTitleSsh;

  /// No description provided for @svcDescSsh.
  ///
  /// In en, this message translates to:
  /// **'Shell administration & SFTP (recommend disabling password auth)'**
  String get svcDescSsh;

  /// No description provided for @svcTitleUps.
  ///
  /// In en, this message translates to:
  /// **'UPS Power Guard'**
  String get svcTitleUps;

  /// No description provided for @svcDescUps.
  ///
  /// In en, this message translates to:
  /// **'Graceful auto-shutdown on battery to protect ZFS pools'**
  String get svcDescUps;

  /// No description provided for @svcTitleNfs.
  ///
  /// In en, this message translates to:
  /// **'NFS Network Shares'**
  String get svcTitleNfs;

  /// No description provided for @svcDescNfs.
  ///
  /// In en, this message translates to:
  /// **'High-speed mounts for Linux, Proxmox, K8s & media players'**
  String get svcDescNfs;

  /// No description provided for @svcTitleFtp.
  ///
  /// In en, this message translates to:
  /// **'FTP File Transfer'**
  String get svcTitleFtp;

  /// No description provided for @svcDescFtp.
  ///
  /// In en, this message translates to:
  /// **'Legacy FTP / FTPS transfer daemon (enable on LAN as needed)'**
  String get svcDescFtp;

  /// No description provided for @svcTitleIscsi.
  ///
  /// In en, this message translates to:
  /// **'iSCSI Block Target'**
  String get svcTitleIscsi;

  /// No description provided for @svcDescIscsi.
  ///
  /// In en, this message translates to:
  /// **'SAN block-level storage sharing'**
  String get svcDescIscsi;

  /// No description provided for @svcTitleNvmeof.
  ///
  /// In en, this message translates to:
  /// **'NVMe-oF Block Storage'**
  String get svcTitleNvmeof;

  /// No description provided for @svcDescNvmeof.
  ///
  /// In en, this message translates to:
  /// **'High-speed NVMe over Fabrics block storage'**
  String get svcDescNvmeof;

  /// No description provided for @svcDescGeneric.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS system daemon'**
  String get svcDescGeneric;

  /// No description provided for @svcSshConfigBrief.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} · Password Auth: {p1} · Root: {p2}'**
  String svcSshConfigBrief(String p0, String p1, String p2);

  /// No description provided for @svcToggleStarted.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" started.'**
  String svcToggleStarted(String p0);

  /// No description provided for @svcToggleStopped.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" stopped.'**
  String svcToggleStopped(String p0);

  /// No description provided for @svcAutostartOn.
  ///
  /// In en, this message translates to:
  /// **'Autostart enabled for \"{p0}\".'**
  String svcAutostartOn(String p0);

  /// No description provided for @svcAutostartOff.
  ///
  /// In en, this message translates to:
  /// **'Autostart disabled for \"{p0}\".'**
  String svcAutostartOff(String p0);

  /// No description provided for @sysNavGroupAlerts.
  ///
  /// In en, this message translates to:
  /// **'Alerts & UPS'**
  String get sysNavGroupAlerts;

  /// No description provided for @sysNavGroupSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security & Audit'**
  String get sysNavGroupSecurity;

  /// No description provided for @sysNavGroupNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network & Services'**
  String get sysNavGroupNetwork;

  /// No description provided for @sysNavGroupAutomation.
  ///
  /// In en, this message translates to:
  /// **'System & Automation'**
  String get sysNavGroupAutomation;

  /// No description provided for @sysTabTitleServices.
  ///
  /// In en, this message translates to:
  /// **'System Services'**
  String get sysTabTitleServices;

  /// No description provided for @sysTabTitleAutomation.
  ///
  /// In en, this message translates to:
  /// **'Automation & Boot Envs'**
  String get sysTabTitleAutomation;

  /// No description provided for @sysTabTitleGeneral.
  ///
  /// In en, this message translates to:
  /// **'General, Keys & Compat'**
  String get sysTabTitleGeneral;

  /// No description provided for @sysTabTitleDefault.
  ///
  /// In en, this message translates to:
  /// **'System Management'**
  String get sysTabTitleDefault;

  /// No description provided for @vmPresetHintHaos.
  ///
  /// In en, this message translates to:
  /// **'Recommended for Home Assistant OS: 2 vCPU / 4 GiB / UEFI / noVNC'**
  String get vmPresetHintHaos;

  /// No description provided for @vmPresetHintUbuntu.
  ///
  /// In en, this message translates to:
  /// **'General Linux server: 2 vCPU / 4 GiB / UEFI / VirtIO'**
  String get vmPresetHintUbuntu;

  /// No description provided for @vmPresetHintWindows.
  ///
  /// In en, this message translates to:
  /// **'Desktop / office VM: 4 vCPU / 8 GiB / UEFI / noVNC'**
  String get vmPresetHintWindows;

  /// No description provided for @vmPresetTitleOpenwrt.
  ///
  /// In en, this message translates to:
  /// **'OpenWrt Router'**
  String get vmPresetTitleOpenwrt;

  /// No description provided for @vmPresetHintOpenwrt.
  ///
  /// In en, this message translates to:
  /// **'Lightweight side-router: 2 vCPU / 1 GiB / UEFI / VirtIO NIC'**
  String get vmPresetHintOpenwrt;

  /// No description provided for @auditGroupStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage & Hardware Health'**
  String get auditGroupStorage;

  /// No description provided for @auditGroupProtection.
  ///
  /// In en, this message translates to:
  /// **'Data Protection & DR'**
  String get auditGroupProtection;

  /// No description provided for @auditGroupSecurity.
  ///
  /// In en, this message translates to:
  /// **'Accounts & Network Security'**
  String get auditGroupSecurity;

  /// No description provided for @auditGroupRuntime.
  ///
  /// In en, this message translates to:
  /// **'Apps & Virtualization Runtime'**
  String get auditGroupRuntime;

  /// No description provided for @auditSummaryOkOnly.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} passed'**
  String auditSummaryOkOnly(String p0, String p1);

  /// No description provided for @auditSummaryOkWarn.
  ///
  /// In en, this message translates to:
  /// **'{p0}/{p1} passed • {p2} need review'**
  String auditSummaryOkWarn(String p0, String p1, String p2);

  /// No description provided for @auditSecPools.
  ///
  /// In en, this message translates to:
  /// **'POOLS'**
  String get auditSecPools;

  /// No description provided for @auditSecSpaces.
  ///
  /// In en, this message translates to:
  /// **'SPACES'**
  String get auditSecSpaces;

  /// No description provided for @auditSecUsers.
  ///
  /// In en, this message translates to:
  /// **'USERS'**
  String get auditSecUsers;

  /// No description provided for @auditSecSnapshots.
  ///
  /// In en, this message translates to:
  /// **'SNAPSHOTS'**
  String get auditSecSnapshots;

  /// No description provided for @auditSecApps.
  ///
  /// In en, this message translates to:
  /// **'APPS'**
  String get auditSecApps;

  /// No description provided for @auditSecServices.
  ///
  /// In en, this message translates to:
  /// **'SERVICES'**
  String get auditSecServices;

  /// No description provided for @auditSecSecurity.
  ///
  /// In en, this message translates to:
  /// **'SECURITY'**
  String get auditSecSecurity;

  /// No description provided for @auditSecVms.
  ///
  /// In en, this message translates to:
  /// **'VMS'**
  String get auditSecVms;

  /// No description provided for @auditSecNetwork.
  ///
  /// In en, this message translates to:
  /// **'NETWORK'**
  String get auditSecNetwork;

  /// No description provided for @auditSecCron.
  ///
  /// In en, this message translates to:
  /// **'CRON'**
  String get auditSecCron;

  /// No description provided for @auditSecScripts.
  ///
  /// In en, this message translates to:
  /// **'SCRIPTS'**
  String get auditSecScripts;

  /// No description provided for @auditSecNfs.
  ///
  /// In en, this message translates to:
  /// **'NFS'**
  String get auditSecNfs;

  /// No description provided for @auditSecSystem.
  ///
  /// In en, this message translates to:
  /// **'SYSTEM'**
  String get auditSecSystem;

  /// No description provided for @spacePresetPhotos.
  ///
  /// In en, this message translates to:
  /// **'Family Photos'**
  String get spacePresetPhotos;

  /// No description provided for @spacePresetMedia.
  ///
  /// In en, this message translates to:
  /// **'Media Library'**
  String get spacePresetMedia;

  /// No description provided for @spacePresetDocs.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get spacePresetDocs;

  /// No description provided for @spacePresetBackup.
  ///
  /// In en, this message translates to:
  /// **'Device Backups'**
  String get spacePresetBackup;

  /// No description provided for @spaceQuickCreateCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide quick create'**
  String get spaceQuickCreateCollapse;

  /// No description provided for @spaceQuickCreateExpand.
  ///
  /// In en, this message translates to:
  /// **'Create first family member'**
  String get spaceQuickCreateExpand;

  /// No description provided for @spaceQuickUserHint.
  ///
  /// In en, this message translates to:
  /// **'Username (e.g. alex)'**
  String get spaceQuickUserHint;

  /// No description provided for @spaceQuickNickHint.
  ///
  /// In en, this message translates to:
  /// **'Display Name (optional)'**
  String get spaceQuickNickHint;

  /// No description provided for @spaceQuickPwdHint.
  ///
  /// In en, this message translates to:
  /// **'Password (min 4 chars)'**
  String get spaceQuickPwdHint;

  /// No description provided for @apiCompatRbacHiddenReason.
  ///
  /// In en, this message translates to:
  /// **'Hidden by current read-only/restricted account permissions (not a {p0} API incompatibility)'**
  String apiCompatRbacHiddenReason(String p0);

  /// No description provided for @cronJobEnabledToast.
  ///
  /// In en, this message translates to:
  /// **'Cron job \"{p0}\" enabled'**
  String cronJobEnabledToast(String p0);

  /// No description provided for @cronJobPausedToast.
  ///
  /// In en, this message translates to:
  /// **'Cron job \"{p0}\" paused'**
  String cronJobPausedToast(String p0);

  /// No description provided for @poolAutoTrimOnToast.
  ///
  /// In en, this message translates to:
  /// **'Set Auto-TRIM on \"{p0}\" to ON.'**
  String poolAutoTrimOnToast(String p0);

  /// No description provided for @poolAutoTrimOffToast.
  ///
  /// In en, this message translates to:
  /// **'Set Auto-TRIM on \"{p0}\" to OFF.'**
  String poolAutoTrimOffToast(String p0);

  /// No description provided for @sec2faUserBound.
  ///
  /// In en, this message translates to:
  /// **'Current Admin ({p0}): TOTP Bound'**
  String sec2faUserBound(String p0);

  /// No description provided for @sec2faUserUnbound.
  ///
  /// In en, this message translates to:
  /// **'Current Admin ({p0}): Not Bound'**
  String sec2faUserUnbound(String p0);

  /// No description provided for @secTimezoneChip.
  ///
  /// In en, this message translates to:
  /// **'Timezone: {p0}'**
  String secTimezoneChip(String p0);

  /// No description provided for @secTimezoneAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get secTimezoneAuto;

  /// No description provided for @genTimezoneHttpsSummary.
  ///
  /// In en, this message translates to:
  /// **'Timezone: {p0} • Force HTTPS: {p1}'**
  String genTimezoneHttpsSummary(String p0, String p1);

  /// No description provided for @tlsCertSummaryActive.
  ///
  /// In en, this message translates to:
  /// **'Active WebUI cert: {p0}{p1} · {p2} total'**
  String tlsCertSummaryActive(String p0, String p1, String p2);

  /// No description provided for @tlsCertExpiredSuffix.
  ///
  /// In en, this message translates to:
  /// **' (expired {p0}d ago)'**
  String tlsCertExpiredSuffix(String p0);

  /// No description provided for @tlsCertDaysLeftSuffix.
  ///
  /// In en, this message translates to:
  /// **' ({p0}d left)'**
  String tlsCertDaysLeftSuffix(String p0);

  /// No description provided for @scrutinyUrlHint.
  ///
  /// In en, this message translates to:
  /// **'http://192.168.1.50:30080 or https://scrutiny.home.arpa'**
  String get scrutinyUrlHint;

  /// No description provided for @protLifetimeKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep {p0} {p1}'**
  String protLifetimeKeep(String p0, String p1);

  /// No description provided for @protUnitHour.
  ///
  /// In en, this message translates to:
  /// **'hour(s)'**
  String get protUnitHour;

  /// No description provided for @protUnitDay.
  ///
  /// In en, this message translates to:
  /// **'day(s)'**
  String get protUnitDay;

  /// No description provided for @protUnitWeek.
  ///
  /// In en, this message translates to:
  /// **'week(s)'**
  String get protUnitWeek;

  /// No description provided for @protUnitMonth.
  ///
  /// In en, this message translates to:
  /// **'month(s)'**
  String get protUnitMonth;

  /// No description provided for @protUnitYear.
  ///
  /// In en, this message translates to:
  /// **'year(s)'**
  String get protUnitYear;

  /// No description provided for @protSnapTaskEnabled.
  ///
  /// In en, this message translates to:
  /// **'Snapshot task \"{p0}\" enabled'**
  String protSnapTaskEnabled(String p0);

  /// No description provided for @protSnapTaskPaused.
  ///
  /// In en, this message translates to:
  /// **'Snapshot task \"{p0}\" paused'**
  String protSnapTaskPaused(String p0);

  /// No description provided for @protSnapTaskMeta.
  ///
  /// In en, this message translates to:
  /// **'Recursive: {p0} • Naming: {p1}'**
  String protSnapTaskMeta(String p0, String p1);

  /// No description provided for @protCloudSyncEnabled.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync \"{p0}\" enabled'**
  String protCloudSyncEnabled(String p0);

  /// No description provided for @protCloudSyncPaused.
  ///
  /// In en, this message translates to:
  /// **'Cloud Sync \"{p0}\" paused'**
  String protCloudSyncPaused(String p0);

  /// No description provided for @protWebdavOtherLabel.
  ///
  /// In en, this message translates to:
  /// **'Other / Alist / WebDAV'**
  String get protWebdavOtherLabel;

  /// No description provided for @protResticPwdRequired.
  ///
  /// In en, this message translates to:
  /// **'Repository Password (required, redacted)'**
  String get protResticPwdRequired;

  /// No description provided for @protResticPwdReset.
  ///
  /// In en, this message translates to:
  /// **'Reset Repository Password (leave blank to keep)'**
  String get protResticPwdReset;

  /// No description provided for @lxcSummaryBasic.
  ///
  /// In en, this message translates to:
  /// **'{p0} container(s) • {p1} running'**
  String lxcSummaryBasic(String p0, String p1);

  /// No description provided for @lxcSummaryWithPool.
  ///
  /// In en, this message translates to:
  /// **'{p0} container(s) • {p1} running • Pool {p2}'**
  String lxcSummaryWithPool(String p0, String p1, String p2);

  /// No description provided for @s3SummaryBasic.
  ///
  /// In en, this message translates to:
  /// **'{p0} bucket(s) • {p1}'**
  String s3SummaryBasic(String p0, String p1);

  /// No description provided for @s3SummaryWithRegion.
  ///
  /// In en, this message translates to:
  /// **'{p0} bucket(s) • {p1} • {p2}'**
  String s3SummaryWithRegion(String p0, String p1, String p2);

  /// No description provided for @nfsSummaryRestricted.
  ///
  /// In en, this message translates to:
  /// **'{p0} exports • Access controlled'**
  String nfsSummaryRestricted(String p0);

  /// No description provided for @nfsSummaryUnrestricted.
  ///
  /// In en, this message translates to:
  /// **'{p0} exports • {p1} unrestricted'**
  String nfsSummaryUnrestricted(String p0, String p1);

  /// No description provided for @nfsNetworksHostsMeta.
  ///
  /// In en, this message translates to:
  /// **'Networks: {p0} • Hosts: {p1}'**
  String nfsNetworksHostsMeta(String p0, String p1);

  /// No description provided for @webshareSummaryCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} WebShare(s){p1}{p2}'**
  String webshareSummaryCount(String p0, String p1, String p2);

  /// No description provided for @webshareTrueSearchTag.
  ///
  /// In en, this message translates to:
  /// **' • TrueSearch On'**
  String get webshareTrueSearchTag;

  /// No description provided for @webshareMcpTag.
  ///
  /// In en, this message translates to:
  /// **' • AI MCP On'**
  String get webshareMcpTag;

  /// No description provided for @acctUserProMeta.
  ///
  /// In en, this message translates to:
  /// **'Shell: {p0} • SMB: {p1} • SSH Key: {p2}'**
  String acctUserProMeta(String p0, String p1, String p2);

  /// No description provided for @acctUserSimpleMeta.
  ///
  /// In en, this message translates to:
  /// **'File Sharing: {p0} • Status: {p1}'**
  String acctUserSimpleMeta(String p0, String p1);

  /// No description provided for @acctUserSshSet.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get acctUserSshSet;

  /// No description provided for @acctUserSshNone.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get acctUserSshNone;

  /// No description provided for @acctUserLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get acctUserLocked;

  /// No description provided for @acctUserActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get acctUserActive;

  /// No description provided for @acctGroupSummary.
  ///
  /// In en, this message translates to:
  /// **'{p0} members{p1}{p2}'**
  String acctGroupSummary(String p0, String p1, String p2);

  /// No description provided for @acctGroupSmbTag.
  ///
  /// In en, this message translates to:
  /// **' • SMB'**
  String get acctGroupSmbTag;

  /// No description provided for @acctGroupBuiltinTag.
  ///
  /// In en, this message translates to:
  /// **' • Built-in'**
  String get acctGroupBuiltinTag;

  /// No description provided for @acctGroupMembersNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get acctGroupMembersNone;

  /// No description provided for @statusEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get statusEnabled;

  /// No description provided for @statusClosed.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get statusClosed;

  /// No description provided for @statusOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get statusOff;

  /// No description provided for @statusDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get statusDefault;

  /// No description provided for @acctGroupMembersList.
  ///
  /// In en, this message translates to:
  /// **'Members: {p0}'**
  String acctGroupMembersList(String p0);

  /// No description provided for @appsDescQbittorrent.
  ///
  /// In en, this message translates to:
  /// **'Clean BT / PT downloader saving straight to your Shared Space (powered by Official TrueNAS Catalog).'**
  String get appsDescQbittorrent;

  /// No description provided for @appsDescOpenlist.
  ///
  /// In en, this message translates to:
  /// **'Aggregate cloud drives and WebDAV alongside your local NAS folders in one web portal.'**
  String get appsDescOpenlist;

  /// No description provided for @syncCustomFolderIdHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get syncCustomFolderIdHide;

  /// No description provided for @syncCustomFolderIdShow.
  ///
  /// In en, this message translates to:
  /// **'Custom ID'**
  String get syncCustomFolderIdShow;

  /// No description provided for @composeBlockedProtectedMount.
  ///
  /// In en, this message translates to:
  /// **'Blocked: mount path {p0} belongs to a Read-Only Protected dataset (native ACL). Choose a writable Shared Space or switch to a Docker named volume.'**
  String composeBlockedProtectedMount(String p0);

  /// No description provided for @connLanHostHint.
  ///
  /// In en, this message translates to:
  /// **'192.168.1.50 or 192.168.1.50:8443'**
  String get connLanHostHint;

  /// No description provided for @connRemoteHostHint.
  ///
  /// In en, this message translates to:
  /// **'nas.tailnet.ts.net or nas.example.com:8443'**
  String get connRemoteHostHint;

  /// No description provided for @appEditProtectedBindWarn.
  ///
  /// In en, this message translates to:
  /// **'Note: Mounting Read-Only Protected dataset(s) ({p0}) — native ACLs will NOT be modified.'**
  String appEditProtectedBindWarn(String p0);

  /// No description provided for @catFieldHintPrivatePwd.
  ///
  /// In en, this message translates to:
  /// **'Auto-generated strong random password managed internally by the app; usually no manual record needed.'**
  String get catFieldHintPrivatePwd;

  /// No description provided for @catFieldHintImageVer.
  ///
  /// In en, this message translates to:
  /// **'Keep the official recommended version; avoid downgrading across major releases.'**
  String get catFieldHintImageVer;

  /// No description provided for @catFieldHintMl.
  ///
  /// In en, this message translates to:
  /// **'Enables local face recognition and smart search (uses extra RAM and CPU/GPU).'**
  String get catFieldHintMl;

  /// No description provided for @dryRunConfirmDestructive.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get dryRunConfirmDestructive;

  /// No description provided for @cmdSecAssets.
  ///
  /// In en, this message translates to:
  /// **'LIVE NAS ASSETS'**
  String get cmdSecAssets;

  /// No description provided for @cmdSecActions.
  ///
  /// In en, this message translates to:
  /// **'QUICK COMMANDS'**
  String get cmdSecActions;

  /// No description provided for @cmdSecPages.
  ///
  /// In en, this message translates to:
  /// **'PAGES'**
  String get cmdSecPages;

  /// No description provided for @cmdSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search pools, shares, VMs, NICs, quick commands or pages...'**
  String get cmdSearchPlaceholder;

  /// No description provided for @cmdClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get cmdClearSearch;

  /// No description provided for @cmdCloseEsc.
  ///
  /// In en, this message translates to:
  /// **'Close (Esc)'**
  String get cmdCloseEsc;

  /// No description provided for @cmdNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching assets or commands. Try \"storage\", \"backup\", \"readonly\", \"vm\", or \"network\".'**
  String get cmdNoMatches;

  /// No description provided for @cmdBadgePro.
  ///
  /// In en, this message translates to:
  /// **'PRO'**
  String get cmdBadgePro;

  /// No description provided for @cmdHintMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get cmdHintMove;

  /// No description provided for @cmdHintRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get cmdHintRun;

  /// No description provided for @cmdMatchCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} matches'**
  String cmdMatchCount(String p0);

  /// No description provided for @cmdDiskUnused.
  ///
  /// In en, this message translates to:
  /// **'Unused'**
  String get cmdDiskUnused;

  /// No description provided for @cmdAssetPoolTitle.
  ///
  /// In en, this message translates to:
  /// **'Pool · {p0}'**
  String cmdAssetPoolTitle(String p0);

  /// No description provided for @cmdAssetPoolSub.
  ///
  /// In en, this message translates to:
  /// **'{p0} · {p1}% used · Jump to bays'**
  String cmdAssetPoolSub(String p0, String p1);

  /// No description provided for @cmdAssetPoolKw.
  ///
  /// In en, this message translates to:
  /// **'pool zfs storage {p0} {p1}'**
  String cmdAssetPoolKw(String p0, String p1);

  /// No description provided for @cmdAssetDiskTitle.
  ///
  /// In en, this message translates to:
  /// **'Disk · {p0} ({p1})'**
  String cmdAssetDiskTitle(String p0, String p1);

  /// No description provided for @cmdAssetDiskKw.
  ///
  /// In en, this message translates to:
  /// **'disk drive bay smart nvme hdd ssd {p0}'**
  String cmdAssetDiskKw(String p0);

  /// No description provided for @cmdAssetShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share · {p0}'**
  String cmdAssetShareTitle(String p0);

  /// No description provided for @cmdAssetShareKw.
  ///
  /// In en, this message translates to:
  /// **'share smb folder {p0}'**
  String cmdAssetShareKw(String p0);

  /// No description provided for @cmdAssetAppTitle.
  ///
  /// In en, this message translates to:
  /// **'App · {p0}'**
  String cmdAssetAppTitle(String p0);

  /// No description provided for @cmdAssetAppUpgradeTag.
  ///
  /// In en, this message translates to:
  /// **' · Upgrade available'**
  String get cmdAssetAppUpgradeTag;

  /// No description provided for @cmdAssetAppKw.
  ///
  /// In en, this message translates to:
  /// **'app docker container {p0}'**
  String cmdAssetAppKw(String p0);

  /// No description provided for @cmdAssetVmTitle.
  ///
  /// In en, this message translates to:
  /// **'VM · {p0}'**
  String cmdAssetVmTitle(String p0);

  /// No description provided for @cmdAssetVmKw.
  ///
  /// In en, this message translates to:
  /// **'vm kvm {p0}'**
  String cmdAssetVmKw(String p0);

  /// No description provided for @cmdAssetLxcTitle.
  ///
  /// In en, this message translates to:
  /// **'LXC · {p0}'**
  String cmdAssetLxcTitle(String p0);

  /// No description provided for @cmdAssetLxcKw.
  ///
  /// In en, this message translates to:
  /// **'lxc container {p0}'**
  String cmdAssetLxcKw(String p0);

  /// No description provided for @cmdAssetNicTitle.
  ///
  /// In en, this message translates to:
  /// **'NIC · {p0}'**
  String cmdAssetNicTitle(String p0);

  /// No description provided for @cmdAssetNicKw.
  ///
  /// In en, this message translates to:
  /// **'nic interface network ip {p0}'**
  String cmdAssetNicKw(String p0);

  /// No description provided for @cmdAssetSvcTitle.
  ///
  /// In en, this message translates to:
  /// **'Service · {p0}'**
  String cmdAssetSvcTitle(String p0);

  /// No description provided for @cmdAssetSvcKw.
  ///
  /// In en, this message translates to:
  /// **'service daemon {p0}'**
  String cmdAssetSvcKw(String p0);

  /// No description provided for @cmdActCareTitle.
  ///
  /// In en, this message translates to:
  /// **'Open Recommended Care Pack'**
  String get cmdActCareTitle;

  /// No description provided for @cmdActCareSub.
  ///
  /// In en, this message translates to:
  /// **'Configure timezone, NTP, HTTPS, Scrub & Auto-TRIM in 1 flow'**
  String get cmdActCareSub;

  /// No description provided for @cmdActCareKw.
  ///
  /// In en, this message translates to:
  /// **'care pack scrub trim smart ntp https'**
  String get cmdActCareKw;

  /// No description provided for @cmdActRefreshTitle.
  ///
  /// In en, this message translates to:
  /// **'Refresh All NAS Telemetry'**
  String get cmdActRefreshTitle;

  /// No description provided for @cmdActRefreshSub.
  ///
  /// In en, this message translates to:
  /// **'Force refresh pools, shares, apps & system alerts'**
  String get cmdActRefreshSub;

  /// No description provided for @cmdActRefreshKw.
  ///
  /// In en, this message translates to:
  /// **'refresh reload sync'**
  String get cmdActRefreshKw;

  /// No description provided for @cmdActLockRoTitle.
  ///
  /// In en, this message translates to:
  /// **'Lock Read-Only Safety Mode'**
  String get cmdActLockRoTitle;

  /// No description provided for @cmdActUnlockRoTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock Full Admin'**
  String get cmdActUnlockRoTitle;

  /// No description provided for @cmdActLockRoSub.
  ///
  /// In en, this message translates to:
  /// **'Lock all writes locally without wiping cached views'**
  String get cmdActLockRoSub;

  /// No description provided for @cmdActUnlockRoSub.
  ///
  /// In en, this message translates to:
  /// **'Restore write access for the active server'**
  String get cmdActUnlockRoSub;

  /// No description provided for @cmdActRoKw.
  ///
  /// In en, this message translates to:
  /// **'readonly lock unlock safe'**
  String get cmdActRoKw;

  /// No description provided for @cmdActRestartSmbTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart SMB File Sharing Service'**
  String get cmdActRestartSmbTitle;

  /// No description provided for @cmdActRestartSmbSub.
  ///
  /// In en, this message translates to:
  /// **'Preview & restart SMB daemon to refresh share sessions'**
  String get cmdActRestartSmbSub;

  /// No description provided for @cmdActRestartSmbKw.
  ///
  /// In en, this message translates to:
  /// **'restart smb cifs service'**
  String get cmdActRestartSmbKw;

  /// No description provided for @cmdActRestartSmbOk.
  ///
  /// In en, this message translates to:
  /// **'SMB service restarted'**
  String get cmdActRestartSmbOk;

  /// No description provided for @cmdActScrubTitle.
  ///
  /// In en, this message translates to:
  /// **'Inspect & Scrub Pool \"{p0}\"'**
  String cmdActScrubTitle(String p0);

  /// No description provided for @cmdActScrubSub.
  ///
  /// In en, this message translates to:
  /// **'Jump directly to pool bays to run ZFS Scrub'**
  String get cmdActScrubSub;

  /// No description provided for @cmdActScrubKw.
  ///
  /// In en, this message translates to:
  /// **'scrub pool verify {p0}'**
  String cmdActScrubKw(String p0);

  /// No description provided for @cmdActActivityTitle.
  ///
  /// In en, this message translates to:
  /// **'Open Activity Center (Alerts & Jobs)'**
  String get cmdActActivityTitle;

  /// No description provided for @cmdActActivitySub.
  ///
  /// In en, this message translates to:
  /// **'Inspect active alerts, live running jobs & error details'**
  String get cmdActActivitySub;

  /// No description provided for @cmdActActivityKw.
  ///
  /// In en, this message translates to:
  /// **'activity alert job task queue'**
  String get cmdActActivityKw;

  /// No description provided for @cmdActThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Toggle Light / Dark Theme'**
  String get cmdActThemeTitle;

  /// No description provided for @cmdActThemeSub.
  ///
  /// In en, this message translates to:
  /// **'Switch immediately between Light and Dark appearance'**
  String get cmdActThemeSub;

  /// No description provided for @cmdActThemeKw.
  ///
  /// In en, this message translates to:
  /// **'theme dark light mode appearance'**
  String get cmdActThemeKw;

  /// No description provided for @cmdActWebuiTitle.
  ///
  /// In en, this message translates to:
  /// **'Open TrueNAS Native WebUI'**
  String get cmdActWebuiTitle;

  /// No description provided for @cmdActWebuiKw.
  ///
  /// In en, this message translates to:
  /// **'native webui truenas browser'**
  String get cmdActWebuiKw;

  /// No description provided for @cmdActModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Toggle Simple / Pro Workspace Mode'**
  String get cmdActModeTitle;

  /// No description provided for @cmdActModeSub.
  ///
  /// In en, this message translates to:
  /// **'Switch immediately between Simple plain-language deck and Pro cockpit'**
  String get cmdActModeSub;

  /// No description provided for @cmdActModeKw.
  ///
  /// In en, this message translates to:
  /// **'mode simple pro technical toggle'**
  String get cmdActModeKw;

  /// No description provided for @cmdNavOverviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Overview & System Pulse'**
  String get cmdNavOverviewTitle;

  /// No description provided for @cmdNavOverviewSub.
  ///
  /// In en, this message translates to:
  /// **'Health status, live CPU/RAM/NIC pulse & active alerts'**
  String get cmdNavOverviewSub;

  /// No description provided for @cmdNavOverviewKw.
  ///
  /// In en, this message translates to:
  /// **'overview dashboard pulse cpu ram arc alerts'**
  String get cmdNavOverviewKw;

  /// No description provided for @cmdNavPoolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Storage Pools & Drive Bays'**
  String get cmdNavPoolsTitle;

  /// No description provided for @cmdNavPoolsSub.
  ///
  /// In en, this message translates to:
  /// **'Pool capacity, drive bays, guided replacement & Scrub'**
  String get cmdNavPoolsSub;

  /// No description provided for @cmdNavPoolsKw.
  ///
  /// In en, this message translates to:
  /// **'storage pool disk bay scrub trim zfs'**
  String get cmdNavPoolsKw;

  /// No description provided for @cmdNavDatasetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Datasets & ZVOLs (Encrypted Unlock)'**
  String get cmdNavDatasetsTitle;

  /// No description provided for @cmdNavDatasetsSub.
  ///
  /// In en, this message translates to:
  /// **'Hierarchical ZFS datasets, ZVOLs & encrypted dataset unlock'**
  String get cmdNavDatasetsSub;

  /// No description provided for @cmdNavDatasetsKw.
  ///
  /// In en, this message translates to:
  /// **'dataset zvol zfs tree quota unlock lock encryption'**
  String get cmdNavDatasetsKw;

  /// No description provided for @cmdNavBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup & Sync (3-2-1 Data Protection)'**
  String get cmdNavBackupTitle;

  /// No description provided for @cmdNavBackupSub.
  ///
  /// In en, this message translates to:
  /// **'Periodic snapshots, Cloud Sync, Restic, ZFS Replication & Rsync'**
  String get cmdNavBackupSub;

  /// No description provided for @cmdNavBackupKw.
  ///
  /// In en, this message translates to:
  /// **'backup snapshot cloudsync restic replication rsync 321'**
  String get cmdNavBackupKw;

  /// No description provided for @cmdNavSmartTitle.
  ///
  /// In en, this message translates to:
  /// **'Scheduled S.M.A.R.T. Disk Self-Tests'**
  String get cmdNavSmartTitle;

  /// No description provided for @cmdNavSmartSub.
  ///
  /// In en, this message translates to:
  /// **'Short, Long & Conveyance scheduled SMART self-tests'**
  String get cmdNavSmartSub;

  /// No description provided for @cmdNavSmartKw.
  ///
  /// In en, this message translates to:
  /// **'smart smartctl short long conveyance disk health'**
  String get cmdNavSmartKw;

  /// No description provided for @cmdNavSpacesTitle.
  ///
  /// In en, this message translates to:
  /// **'Shared Folders (SMB)'**
  String get cmdNavSpacesTitle;

  /// No description provided for @cmdNavSpacesSub.
  ///
  /// In en, this message translates to:
  /// **'Shared folders, file browser, connection cards & version history'**
  String get cmdNavSpacesSub;

  /// No description provided for @cmdNavSpacesKw.
  ///
  /// In en, this message translates to:
  /// **'smb share folder space time machine file browser'**
  String get cmdNavSpacesKw;

  /// No description provided for @cmdNavAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Family Members / Users & Groups'**
  String get cmdNavAccountsTitle;

  /// No description provided for @cmdNavAccountsSub.
  ///
  /// In en, this message translates to:
  /// **'Manage users, passwords, SSH public keys & local groups'**
  String get cmdNavAccountsSub;

  /// No description provided for @cmdNavAccountsKw.
  ///
  /// In en, this message translates to:
  /// **'user group account family member ssh key gid pgid'**
  String get cmdNavAccountsKw;

  /// No description provided for @cmdNavNfsTitle.
  ///
  /// In en, this message translates to:
  /// **'NFS Shares, Block Storage & S3'**
  String get cmdNavNfsTitle;

  /// No description provided for @cmdNavNfsSub.
  ///
  /// In en, this message translates to:
  /// **'Manage NFS exports, iSCSI/NVMe-oF targets & Native S3 buckets'**
  String get cmdNavNfsSub;

  /// No description provided for @cmdNavNfsKw.
  ///
  /// In en, this message translates to:
  /// **'nfs iscsi nvme block s3 minio proxmox linux export'**
  String get cmdNavNfsKw;

  /// No description provided for @cmdNavAppsTitle.
  ///
  /// In en, this message translates to:
  /// **'App Center (My Apps & Curated Scenarios)'**
  String get cmdNavAppsTitle;

  /// No description provided for @cmdNavAppsSub.
  ///
  /// In en, this message translates to:
  /// **'Installed apps, remote access, photos, media & official catalog'**
  String get cmdNavAppsSub;

  /// No description provided for @cmdNavAppsKw.
  ///
  /// In en, this message translates to:
  /// **'app docker jellyfin immich tailscale zerotier qbittorrent syncthing'**
  String get cmdNavAppsKw;

  /// No description provided for @cmdNavVmsTitle.
  ///
  /// In en, this message translates to:
  /// **'Virtualization (KVM VMs & LXC Containers)'**
  String get cmdNavVmsTitle;

  /// No description provided for @cmdNavVmsSub.
  ///
  /// In en, this message translates to:
  /// **'Manage KVM VMs, noVNC console, devices & TrueNAS 27.0 LXC'**
  String get cmdNavVmsSub;

  /// No description provided for @cmdNavVmsKw.
  ///
  /// In en, this message translates to:
  /// **'vm kvm qemu lxc container virtual machine haos openwrt windows novnc incus'**
  String get cmdNavVmsKw;

  /// No description provided for @cmdNavNotifTitle.
  ///
  /// In en, this message translates to:
  /// **'Alerts & UPS Power Protection'**
  String get cmdNavNotifTitle;

  /// No description provided for @cmdNavNotifSub.
  ///
  /// In en, this message translates to:
  /// **'Email/Telegram alerts and USB UPS graceful auto-shutdown'**
  String get cmdNavNotifSub;

  /// No description provided for @cmdNavNotifKw.
  ///
  /// In en, this message translates to:
  /// **'mail email smtp alert telegram slack ups battery power'**
  String get cmdNavNotifKw;

  /// No description provided for @cmdNavAuditTitle.
  ///
  /// In en, this message translates to:
  /// **'Security Audit (21 Checks) & Config Vault'**
  String get cmdNavAuditTitle;

  /// No description provided for @cmdNavAuditSub.
  ///
  /// In en, this message translates to:
  /// **'21-check security audit, encrypted config backup/restore & diff'**
  String get cmdNavAuditSub;

  /// No description provided for @cmdNavAuditKw.
  ///
  /// In en, this message translates to:
  /// **'audit security score config vault backup restore diff'**
  String get cmdNavAuditKw;

  /// No description provided for @cmdNavServicesTitle.
  ///
  /// In en, this message translates to:
  /// **'System Services (SMB / SSH / UPS / NFS / FTP)'**
  String get cmdNavServicesTitle;

  /// No description provided for @cmdNavServicesSub.
  ///
  /// In en, this message translates to:
  /// **'Start/stop daemons, autostart and SSH anti-lockout hardening'**
  String get cmdNavServicesSub;

  /// No description provided for @cmdNavServicesKw.
  ///
  /// In en, this message translates to:
  /// **'service daemon ssh smb nfs ftp ups iscsi'**
  String get cmdNavServicesKw;

  /// No description provided for @cmdNavNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'Network Settings (Static IP / DNS / 60s Anti-Lockout)'**
  String get cmdNavNetworkTitle;

  /// No description provided for @cmdNavNetworkSub.
  ///
  /// In en, this message translates to:
  /// **'Static IP, DNS presets, VM bridge br0 & 60s rollback protection'**
  String get cmdNavNetworkSub;

  /// No description provided for @cmdNavNetworkKw.
  ///
  /// In en, this message translates to:
  /// **'network ip static dhcp dns gateway bridge br0 vlan route'**
  String get cmdNavNetworkKw;

  /// No description provided for @cmdNavAutoTitle.
  ///
  /// In en, this message translates to:
  /// **'Automation Scripts & Boot Environments'**
  String get cmdNavAutoTitle;

  /// No description provided for @cmdNavAutoSub.
  ///
  /// In en, this message translates to:
  /// **'Cron jobs, Init/Shutdown scripts, Boot pool scrub & OS rollback'**
  String get cmdNavAutoSub;

  /// No description provided for @cmdNavAutoKw.
  ///
  /// In en, this message translates to:
  /// **'cron init shutdown script boot environment rollback wol'**
  String get cmdNavAutoKw;

  /// No description provided for @cmdNavSecurityTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Security, 2FA & TLS/ACME Certificates'**
  String get cmdNavSecurityTitle;

  /// No description provided for @cmdNavSecuritySub.
  ///
  /// In en, this message translates to:
  /// **'2FA TOTP QR binding, WebUI TLS certificates & ACME DNS-01'**
  String get cmdNavSecuritySub;

  /// No description provided for @cmdNavSecurityKw.
  ///
  /// In en, this message translates to:
  /// **'2fa totp qr tls ssl cert certificate acme cloudflare'**
  String get cmdNavSecurityKw;

  /// No description provided for @cmdNavGeneralTitle.
  ///
  /// In en, this message translates to:
  /// **'System General, Power, API Keys & API Compat'**
  String get cmdNavGeneralTitle;

  /// No description provided for @cmdNavGeneralSub.
  ///
  /// In en, this message translates to:
  /// **'Timezone, NTP, HTTPS, Power, API Keys & core.get_methods matrix'**
  String get cmdNavGeneralSub;

  /// No description provided for @cmdNavGeneralKw.
  ///
  /// In en, this message translates to:
  /// **'general timezone ntp https port api key compat reboot shutdown'**
  String get cmdNavGeneralKw;

  /// No description provided for @cmdNavSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Client Preferences'**
  String get cmdNavSettingsTitle;

  /// No description provided for @cmdNavSettingsSub.
  ///
  /// In en, this message translates to:
  /// **'Workspace mode, refresh rate, theme, language & saved servers'**
  String get cmdNavSettingsSub;

  /// No description provided for @cmdNavSettingsKw.
  ///
  /// In en, this message translates to:
  /// **'settings preferences theme dark language refresh tofu'**
  String get cmdNavSettingsKw;

  /// No description provided for @opsOn.
  ///
  /// In en, this message translates to:
  /// **'ON'**
  String get opsOn;

  /// No description provided for @poolStatusSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended / I/O Halted'**
  String get poolStatusSuspended;

  /// No description provided for @jobProgressStreamInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The connection ended before TrueNAS reported a final result. Check Recent Activity or refresh to verify the task status.'**
  String get jobProgressStreamInterrupted;

  /// No description provided for @tofuKeychainUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Keychain Unavailable — Verify Certificate'**
  String get tofuKeychainUnavailableTitle;

  /// No description provided for @tofuKeychainUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck could not read the saved certificate fingerprint from your device keychain. To protect against interception, PoolDeck will not fall back to system root CAs. Verify the SHA-256 fingerprint below before continuing.'**
  String get tofuKeychainUnavailableBody;

  /// No description provided for @tofuKeychainLinuxHint.
  ///
  /// In en, this message translates to:
  /// **'On Linux desktops, make sure your keyring service (for example gnome-keyring / Secret Service) is unlocked, then retry.'**
  String get tofuKeychainLinuxHint;

  /// No description provided for @tofuRetryKeychainButton.
  ///
  /// In en, this message translates to:
  /// **'Retry Keychain'**
  String get tofuRetryKeychainButton;

  /// No description provided for @tofuTrustSessionOnlyButton.
  ///
  /// In en, this message translates to:
  /// **'Trust for This Session Only'**
  String get tofuTrustSessionOnlyButton;

  /// No description provided for @vaultKeychainUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Config Vault Locked (Keychain Unavailable)'**
  String get vaultKeychainUnavailableTitle;

  /// No description provided for @vaultKeychainUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'The OS keychain is currently unavailable, so PoolDeck cannot verify vault signatures or write new vault entries. Retry unlocking the keychain, or download a backup directly to a local file.'**
  String get vaultKeychainUnavailableBody;

  /// No description provided for @vaultDirectSaveBackupAction.
  ///
  /// In en, this message translates to:
  /// **'Download & Save Directly to File'**
  String get vaultDirectSaveBackupAction;

  /// No description provided for @vaultIntegrityRestoreFromFileAction.
  ///
  /// In en, this message translates to:
  /// **'Restore from Local .tar / .db File'**
  String get vaultIntegrityRestoreFromFileAction;

  /// No description provided for @vaultOpenFolderAction.
  ///
  /// In en, this message translates to:
  /// **'Copy Vault Folder Path'**
  String get vaultOpenFolderAction;

  /// No description provided for @protNoDatasetsAvailableHint.
  ///
  /// In en, this message translates to:
  /// **'No storage pools or datasets are available yet. Create a storage pool first before adding this task.'**
  String get protNoDatasetsAvailableHint;

  /// No description provided for @vaultNoTargetsForNoteHint.
  ///
  /// In en, this message translates to:
  /// **'No pools, spaces, or apps are available yet to attach a note.'**
  String get vaultNoTargetsForNoteHint;

  /// No description provided for @manageDeleteProfileConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Saved Server Profile?'**
  String get manageDeleteProfileConfirmTitle;

  /// No description provided for @manageDeleteProfileConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This permanently removes \"{p0}\", its saved API key in the keychain, and its local config vault data on this device. Your TrueNAS server data will not be affected.'**
  String manageDeleteProfileConfirmBody(String p0);

  /// No description provided for @tofuForgetPinConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget Trusted Certificate?'**
  String get tofuForgetPinConfirmTitle;

  /// No description provided for @tofuForgetPinConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Next time you connect to \"{p0}\", you will need to verify and trust its TLS SHA-256 fingerprint again.'**
  String tofuForgetPinConfirmBody(String p0);

  /// No description provided for @extStoreRemoveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove External App Store?'**
  String get extStoreRemoveConfirmTitle;

  /// No description provided for @extStoreRemoveConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{p0}\" from your synced catalog list? Already installed apps on TrueNAS are unaffected.'**
  String extStoreRemoveConfirmBody(String p0);

  /// No description provided for @copiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copiedToClipboard;

  /// No description provided for @opsNetmaskInvalidError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid CIDR prefix length (1-32 for IPv4, 1-128 for IPv6).'**
  String get opsNetmaskInvalidError;

  /// No description provided for @vmInvalidNumericError.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid positive whole number.'**
  String get vmInvalidNumericError;

  /// No description provided for @bayReadCacheSimple.
  ///
  /// In en, this message translates to:
  /// **'Read Cache'**
  String get bayReadCacheSimple;

  /// No description provided for @bayWriteLogSimple.
  ///
  /// In en, this message translates to:
  /// **'Write Cache'**
  String get bayWriteLogSimple;

  /// No description provided for @bayDedupSimple.
  ///
  /// In en, this message translates to:
  /// **'Dedup Table'**
  String get bayDedupSimple;

  /// No description provided for @bayHotSpareSimple.
  ///
  /// In en, this message translates to:
  /// **'Hot Spare'**
  String get bayHotSpareSimple;

  /// No description provided for @mobNoDataLoaded.
  ///
  /// In en, this message translates to:
  /// **'No data loaded yet'**
  String get mobNoDataLoaded;

  /// No description provided for @syncthingApiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter the Syncthing REST API key.'**
  String get syncthingApiKeyRequired;

  /// No description provided for @syncthingHttpsTofu.
  ///
  /// In en, this message translates to:
  /// **'HTTPS (Trusted Cert)'**
  String get syncthingHttpsTofu;

  /// No description provided for @syncthingActiveVaultsCount.
  ///
  /// In en, this message translates to:
  /// **'Active Vaults ({p0})'**
  String syncthingActiveVaultsCount(String p0);

  /// No description provided for @spaceCreatePoolFirst.
  ///
  /// In en, this message translates to:
  /// **'Create a storage pool first.'**
  String get spaceCreatePoolFirst;

  /// No description provided for @appUpgradeTargetVersion.
  ///
  /// In en, this message translates to:
  /// **'Target version: {p0}'**
  String appUpgradeTargetVersion(String p0);

  /// No description provided for @driveIoErrorsSummary.
  ///
  /// In en, this message translates to:
  /// **'Read: {p0} • Write: {p1} • Checksum: {p2}'**
  String driveIoErrorsSummary(String p0, String p1, String p2);

  /// No description provided for @poolRawCapacityLabel.
  ///
  /// In en, this message translates to:
  /// **'Raw {p0}'**
  String poolRawCapacityLabel(String p0);

  /// No description provided for @extStoreAppsCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} apps · {p1}'**
  String extStoreAppsCount(String p0, String p1);

  /// No description provided for @datasetEncryptedLocked.
  ///
  /// In en, this message translates to:
  /// **'ENCRYPTED (LOCKED)'**
  String get datasetEncryptedLocked;

  /// No description provided for @datasetRecordSizeLabel.
  ///
  /// In en, this message translates to:
  /// **'Record size: {p0}'**
  String datasetRecordSizeLabel(String p0);

  /// No description provided for @lxcDatasetLabel.
  ///
  /// In en, this message translates to:
  /// **'Dataset: {p0}'**
  String lxcDatasetLabel(String p0);

  /// No description provided for @poolDeckLogoSemantics.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck logo'**
  String get poolDeckLogoSemantics;

  /// No description provided for @demoServerDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Home TrueNAS (Demo)'**
  String get demoServerDefaultName;

  /// No description provided for @diskReplacementTooSmall.
  ///
  /// In en, this message translates to:
  /// **'Too small ({p0} < required {p1})'**
  String diskReplacementTooSmall(String p0, String p1);

  /// No description provided for @svcSmbBrief.
  ///
  /// In en, this message translates to:
  /// **'Apple: {p0} • Multi-channel: {p1}'**
  String svcSmbBrief(String p0, String p1);

  /// No description provided for @svcNfsBrief.
  ///
  /// In en, this message translates to:
  /// **'Non-root mount: {p0}'**
  String svcNfsBrief(String p0);

  /// No description provided for @svcFtpBrief.
  ///
  /// In en, this message translates to:
  /// **'Port {p0} • TLS: {p1}'**
  String svcFtpBrief(String p0, String p1);

  /// No description provided for @vmMaxSupportedVcpus.
  ///
  /// In en, this message translates to:
  /// **'Max {p0} vCPU'**
  String vmMaxSupportedVcpus(String p0);

  /// No description provided for @tlsStatusValid.
  ///
  /// In en, this message translates to:
  /// **'Valid'**
  String get tlsStatusValid;

  /// No description provided for @tlsDaysShort.
  ///
  /// In en, this message translates to:
  /// **'{p0}d'**
  String tlsDaysShort(String p0);

  /// No description provided for @opsAwsAccessKeyId.
  ///
  /// In en, this message translates to:
  /// **'AWS Access Key ID'**
  String get opsAwsAccessKeyId;

  /// No description provided for @opsOvhAppKey.
  ///
  /// In en, this message translates to:
  /// **'OVH Application Key'**
  String get opsOvhAppKey;

  /// No description provided for @opsCloudflareApiToken.
  ///
  /// In en, this message translates to:
  /// **'Cloudflare API Token'**
  String get opsCloudflareApiToken;

  /// No description provided for @opsSecretAccessKey.
  ///
  /// In en, this message translates to:
  /// **'Secret Access Key / Application Secret'**
  String get opsSecretAccessKey;

  /// No description provided for @opsOvhConsumerKey.
  ///
  /// In en, this message translates to:
  /// **'OVH Consumer Key'**
  String get opsOvhConsumerKey;

  /// No description provided for @opsSmtpSsl465.
  ///
  /// In en, this message translates to:
  /// **'SSL / Implicit TLS (465)'**
  String get opsSmtpSsl465;

  /// No description provided for @opsSmtpTls587.
  ///
  /// In en, this message translates to:
  /// **'STARTTLS / TLS (587)'**
  String get opsSmtpTls587;

  /// No description provided for @opsSmtpPlain25.
  ///
  /// In en, this message translates to:
  /// **'Plain (25 — LAN Relay only)'**
  String get opsSmtpPlain25;

  /// No description provided for @opsWarningRecommended.
  ///
  /// In en, this message translates to:
  /// **'WARNING (Recommended)'**
  String get opsWarningRecommended;

  /// No description provided for @opsIncomingWebhookUrl.
  ///
  /// In en, this message translates to:
  /// **'Incoming Webhook URL'**
  String get opsIncomingWebhookUrl;

  /// No description provided for @opsDefaultLabel.
  ///
  /// In en, this message translates to:
  /// **'DEFAULT'**
  String get opsDefaultLabel;

  /// No description provided for @opsTotpWindowStrict.
  ///
  /// In en, this message translates to:
  /// **'0 (Strict 30s)'**
  String get opsTotpWindowStrict;

  /// No description provided for @opsTotpWindowRecommended.
  ///
  /// In en, this message translates to:
  /// **'1 (±30s, Recommended)'**
  String get opsTotpWindowRecommended;

  /// No description provided for @opsHttpPortLabel.
  ///
  /// In en, this message translates to:
  /// **'HTTP Port'**
  String get opsHttpPortLabel;

  /// No description provided for @opsHttpsPortLabel.
  ///
  /// In en, this message translates to:
  /// **'HTTPS Port'**
  String get opsHttpsPortLabel;

  /// No description provided for @opsNtpPreferPrefix.
  ///
  /// In en, this message translates to:
  /// **'Prefer • '**
  String get opsNtpPreferPrefix;

  /// No description provided for @opsStandardLabel.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get opsStandardLabel;

  /// No description provided for @opsGatewayPrefix.
  ///
  /// In en, this message translates to:
  /// **'GW {p0}'**
  String opsGatewayPrefix(String p0);

  /// No description provided for @opsIpv4Dhcp.
  ///
  /// In en, this message translates to:
  /// **'IPv4 DHCP'**
  String get opsIpv4Dhcp;

  /// No description provided for @s3AccessKeyIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Access Key ID'**
  String get s3AccessKeyIdLabel;

  /// No description provided for @s3SecretAccessKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Secret Access Key'**
  String get s3SecretAccessKeyLabel;

  /// No description provided for @smbDefaultShareParams.
  ///
  /// In en, this message translates to:
  /// **'Default share parameters'**
  String get smbDefaultShareParams;

  /// No description provided for @smbLegacyShareParams.
  ///
  /// In en, this message translates to:
  /// **'Legacy share parameters'**
  String get smbLegacyShareParams;

  /// No description provided for @smbMultiUserTimeMachine.
  ///
  /// In en, this message translates to:
  /// **'Multi-user Time Machine'**
  String get smbMultiUserTimeMachine;

  /// No description provided for @smbPermFull.
  ///
  /// In en, this message translates to:
  /// **'Full Control'**
  String get smbPermFull;

  /// No description provided for @smbPermChange.
  ///
  /// In en, this message translates to:
  /// **'Read & Write'**
  String get smbPermChange;

  /// No description provided for @tooltipShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get tooltipShowPassword;

  /// No description provided for @tooltipHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get tooltipHidePassword;

  /// No description provided for @tooltipClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get tooltipClearSearch;

  /// No description provided for @tooltipCopyDeviceId.
  ///
  /// In en, this message translates to:
  /// **'Copy Device ID'**
  String get tooltipCopyDeviceId;

  /// No description provided for @tooltipCloseSheet.
  ///
  /// In en, this message translates to:
  /// **'Close panel'**
  String get tooltipCloseSheet;

  /// No description provided for @opsActionFailedFallback.
  ///
  /// In en, this message translates to:
  /// **'Operation failed'**
  String get opsActionFailedFallback;

  /// No description provided for @opsServiceDown.
  ///
  /// In en, this message translates to:
  /// **'DOWN'**
  String get opsServiceDown;

  /// No description provided for @opsInterfacePhysical.
  ///
  /// In en, this message translates to:
  /// **'PHYSICAL'**
  String get opsInterfacePhysical;

  /// No description provided for @acctDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get acctDeleteAction;

  /// No description provided for @acctResetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Password: {p0}'**
  String acctResetPasswordTitle(String p0);

  /// No description provided for @actAbortJobConfirm.
  ///
  /// In en, this message translates to:
  /// **'Abort Job'**
  String get actAbortJobConfirm;

  /// No description provided for @appEdInvalidComposeYamlHint.
  ///
  /// In en, this message translates to:
  /// **'Invalid Compose YAML'**
  String get appEdInvalidComposeYamlHint;

  /// No description provided for @appHubCuratedTab.
  ///
  /// In en, this message translates to:
  /// **'Curated'**
  String get appHubCuratedTab;

  /// No description provided for @appHubOfficialTruenasCatalogBadge.
  ///
  /// In en, this message translates to:
  /// **'Official TrueNAS Catalog'**
  String get appHubOfficialTruenasCatalogBadge;

  /// No description provided for @appHubStoresCount.
  ///
  /// In en, this message translates to:
  /// **'Stores ({p0})'**
  String appHubStoresCount(String p0);

  /// No description provided for @appHubSyncOfficialCatalogAction.
  ///
  /// In en, this message translates to:
  /// **'Sync Official Catalog'**
  String get appHubSyncOfficialCatalogAction;

  /// No description provided for @appHubTruenasOfficialCount.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS Official ({p0})'**
  String appHubTruenasOfficialCount(String p0);

  /// No description provided for @appWizDismissBanner.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get appWizDismissBanner;

  /// No description provided for @appWizEnterAValidTailscaleMagicdnsHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Tailscale MagicDNS hostname or 100.x IP first.'**
  String get appWizEnterAValidTailscaleMagicdnsHint;

  /// No description provided for @auditCheckStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get auditCheckStatusActive;

  /// No description provided for @auditCheckActiveChannelsCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} active'**
  String auditCheckActiveChannelsCount(Object p0);

  /// No description provided for @auditCheckHealthyVmsCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} healthy'**
  String auditCheckHealthyVmsCount(Object p0);

  /// No description provided for @auditCheckHealthyAppsCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} healthy'**
  String auditCheckHealthyAppsCount(Object p0);

  /// No description provided for @auditCheckUpToDateVersion.
  ///
  /// In en, this message translates to:
  /// **'Up to date ({p0})'**
  String auditCheckUpToDateVersion(Object p0);

  /// No description provided for @bayFreeAmount.
  ///
  /// In en, this message translates to:
  /// **'{p0} free'**
  String bayFreeAmount(String p0);

  /// No description provided for @connSavePasswordInOsKeychainZeroNas.
  ///
  /// In en, this message translates to:
  /// **'Save password in OS Keychain (zero NAS writes)'**
  String get connSavePasswordInOsKeychainZeroNas;

  /// No description provided for @connLoginUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get connLoginUsername;

  /// No description provided for @deskCheckingUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get deskCheckingUpdates;

  /// No description provided for @deskCritCount.
  ///
  /// In en, this message translates to:
  /// **'{p0} Crit'**
  String deskCritCount(String p0);

  /// No description provided for @deskManageAction.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get deskManageAction;

  /// No description provided for @deskSharesAppsSummary.
  ///
  /// In en, this message translates to:
  /// **'{p0} Shares · {p1} Apps'**
  String deskSharesAppsSummary(String p0, String p1);

  /// No description provided for @fbrUploadFileAction.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get fbrUploadFileAction;

  /// No description provided for @mobAlertsUpsItem.
  ///
  /// In en, this message translates to:
  /// **'Alerts & UPS'**
  String get mobAlertsUpsItem;

  /// No description provided for @mobImportPoolAction.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get mobImportPoolAction;

  /// No description provided for @netPlanCloneBootEnvironmentStep.
  ///
  /// In en, this message translates to:
  /// **'Clone boot environment'**
  String get netPlanCloneBootEnvironmentStep;

  /// No description provided for @netPlanCreateCronJobStep.
  ///
  /// In en, this message translates to:
  /// **'Create cron job \"{p0}\"'**
  String netPlanCreateCronJobStep(Object p0);

  /// No description provided for @netPlanDeleteCronJobStep.
  ///
  /// In en, this message translates to:
  /// **'Delete cron job #{p0}'**
  String netPlanDeleteCronJobStep(Object p0);

  /// No description provided for @netPlanUpdateCronJobStep.
  ///
  /// In en, this message translates to:
  /// **'Update cron job #{p0}'**
  String netPlanUpdateCronJobStep(Object p0);

  /// No description provided for @opsStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get opsStatusActive;

  /// No description provided for @opsAddInitShutdownScriptAction.
  ///
  /// In en, this message translates to:
  /// **'Add Init / Shutdown Script'**
  String get opsAddInitShutdownScriptAction;

  /// No description provided for @opsAlertChannelName.
  ///
  /// In en, this message translates to:
  /// **'Channel Name'**
  String get opsAlertChannelName;

  /// No description provided for @opsCompatibleCount.
  ///
  /// In en, this message translates to:
  /// **'Compatible ({p0})'**
  String opsCompatibleCount(String p0);

  /// No description provided for @opsConfigureParams.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get opsConfigureParams;

  /// No description provided for @opsDaysLeftInline.
  ///
  /// In en, this message translates to:
  /// **' · {p0}d left'**
  String opsDaysLeftInline(String p0);

  /// No description provided for @opsDescriptionNote.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get opsDescriptionNote;

  /// No description provided for @opsDescriptionDetail.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get opsDescriptionDetail;

  /// No description provided for @opsDescriptionInterface.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get opsDescriptionInterface;

  /// No description provided for @opsDomShort.
  ///
  /// In en, this message translates to:
  /// **'Day of Month (DoM)'**
  String get opsDomShort;

  /// No description provided for @opsDowShort.
  ///
  /// In en, this message translates to:
  /// **'Day of Week (DoW)'**
  String get opsDowShort;

  /// No description provided for @opsEnabledStatus.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get opsEnabledStatus;

  /// No description provided for @opsEnabledScript.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get opsEnabledScript;

  /// No description provided for @opsHourlySummary.
  ///
  /// In en, this message translates to:
  /// **'Hourly'**
  String get opsHourlySummary;

  /// No description provided for @opsLockedCount.
  ///
  /// In en, this message translates to:
  /// **'Locked ({p0})'**
  String opsLockedCount(String p0);

  /// No description provided for @opsMgmtNicLabel.
  ///
  /// In en, this message translates to:
  /// **'Mgmt NIC'**
  String get opsMgmtNicLabel;

  /// No description provided for @opsStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get opsStatusOff;

  /// No description provided for @opsPlanCreateAlertServiceStep.
  ///
  /// In en, this message translates to:
  /// **'Create alert service'**
  String get opsPlanCreateAlertServiceStep;

  /// No description provided for @opsPlanDeleteAlertServiceStep.
  ///
  /// In en, this message translates to:
  /// **'Delete alert service'**
  String get opsPlanDeleteAlertServiceStep;

  /// No description provided for @opsPlanDeleteNtpServerStep.
  ///
  /// In en, this message translates to:
  /// **'Delete NTP server'**
  String get opsPlanDeleteNtpServerStep;

  /// No description provided for @opsPlanUpdateAlertServiceStep.
  ///
  /// In en, this message translates to:
  /// **'Update alert service'**
  String get opsPlanUpdateAlertServiceStep;

  /// No description provided for @opsPlanUpdateNtpServerStep.
  ///
  /// In en, this message translates to:
  /// **'Update NTP server'**
  String get opsPlanUpdateNtpServerStep;

  /// No description provided for @opsFieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get opsFieldRequired;

  /// No description provided for @opsStaticIpRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get opsStaticIpRequired;

  /// No description provided for @opsTargetNetworkRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get opsTargetNetworkRequired;

  /// No description provided for @opsGatewayIpRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get opsGatewayIpRequired;

  /// No description provided for @opsScriptPathRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get opsScriptPathRequired;

  /// No description provided for @opsShellCommandLabel.
  ///
  /// In en, this message translates to:
  /// **'Shell Command'**
  String get opsShellCommandLabel;

  /// No description provided for @opsTimeoutSecondsShort.
  ///
  /// In en, this message translates to:
  /// **'Timeout (s)'**
  String get opsTimeoutSecondsShort;

  /// No description provided for @opsTimeoutSecondsLabel.
  ///
  /// In en, this message translates to:
  /// **'Command Timeout (s)'**
  String get opsTimeoutSecondsLabel;

  /// No description provided for @prot321BackupWizardTitle.
  ///
  /// In en, this message translates to:
  /// **'3-2-1 Backup Wizard'**
  String get prot321BackupWizardTitle;

  /// No description provided for @protAddSshCredential.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get protAddSshCredential;

  /// No description provided for @protCloudCredentialsSshKeychainSummary.
  ///
  /// In en, this message translates to:
  /// **'{p0} Cloud Credentials • {p1} SSH Keychain'**
  String protCloudCredentialsSshKeychainSummary(String p0, String p1);

  /// No description provided for @protReplicationDirection.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get protReplicationDirection;

  /// No description provided for @protEnabledReplication.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get protEnabledReplication;

  /// No description provided for @protEnabledTask.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get protEnabledTask;

  /// No description provided for @protEnabledScheduled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get protEnabledScheduled;

  /// No description provided for @protEncryptedCloudBackupOption.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Cloud Backup'**
  String get protEncryptedCloudBackupOption;

  /// No description provided for @protPausedBadge.
  ///
  /// In en, this message translates to:
  /// **'PAUSED'**
  String get protPausedBadge;

  /// No description provided for @protPlanCreateRsyncTaskStep.
  ///
  /// In en, this message translates to:
  /// **'Create rsync task \"{p0}\"'**
  String protPlanCreateRsyncTaskStep(Object p0);

  /// No description provided for @protPlanDeleteCloudCredentialStep.
  ///
  /// In en, this message translates to:
  /// **'Delete cloud credential #{p0}'**
  String protPlanDeleteCloudCredentialStep(Object p0);

  /// No description provided for @protPlanDeleteRsyncTaskStep.
  ///
  /// In en, this message translates to:
  /// **'Delete rsync task #{p0}'**
  String protPlanDeleteRsyncTaskStep(Object p0);

  /// No description provided for @protPlanUpdateRsyncTaskStep.
  ///
  /// In en, this message translates to:
  /// **'Update rsync task #{p0}'**
  String protPlanUpdateRsyncTaskStep(Object p0);

  /// No description provided for @protRemoteHostIp.
  ///
  /// In en, this message translates to:
  /// **'Remote Host'**
  String get protRemoteHostIp;

  /// No description provided for @protRunNowSync.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get protRunNowSync;

  /// No description provided for @protRunNowReplicate.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get protRunNowReplicate;

  /// No description provided for @protSshConnectionCred.
  ///
  /// In en, this message translates to:
  /// **'SSH Connection'**
  String get protSshConnectionCred;

  /// No description provided for @protTargetDatasetPath.
  ///
  /// In en, this message translates to:
  /// **'Target Dataset'**
  String get protTargetDatasetPath;

  /// No description provided for @protTaskEnabledSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule enabled'**
  String get protTaskEnabledSchedule;

  /// No description provided for @psWizPasswordMinLengthError.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 4 characters.'**
  String get psWizPasswordMinLengthError;

  /// No description provided for @sharePlanCreateGroupStep.
  ///
  /// In en, this message translates to:
  /// **'Create group \"{p0}\"'**
  String sharePlanCreateGroupStep(Object p0);

  /// No description provided for @sharePlanCreateS3BucketStep.
  ///
  /// In en, this message translates to:
  /// **'Create S3 bucket'**
  String get sharePlanCreateS3BucketStep;

  /// No description provided for @sharePlanDeleteGroupStep.
  ///
  /// In en, this message translates to:
  /// **'Delete group #{p0}'**
  String sharePlanDeleteGroupStep(Object p0);

  /// No description provided for @sharePlanDeleteS3AccessKeyStep.
  ///
  /// In en, this message translates to:
  /// **'Delete S3 access key'**
  String get sharePlanDeleteS3AccessKeyStep;

  /// No description provided for @sharePlanDeregisterS3BucketStep.
  ///
  /// In en, this message translates to:
  /// **'Deregister S3 bucket'**
  String get sharePlanDeregisterS3BucketStep;

  /// No description provided for @sharePlanExpandPoolStep.
  ///
  /// In en, this message translates to:
  /// **'Expand pool \"{p0}\"'**
  String sharePlanExpandPoolStep(Object p0);

  /// No description provided for @sharePlanUpdateGroupStep.
  ///
  /// In en, this message translates to:
  /// **'Update group #{p0}'**
  String sharePlanUpdateGroupStep(Object p0);

  /// No description provided for @sharePlanUpdateS3BucketStep.
  ///
  /// In en, this message translates to:
  /// **'Update S3 bucket'**
  String get sharePlanUpdateS3BucketStep;

  /// No description provided for @sharePlanUpdateSmbShareStep.
  ///
  /// In en, this message translates to:
  /// **'Update SMB share #{p0}'**
  String sharePlanUpdateSmbShareStep(Object p0);

  /// No description provided for @sharePlanUpdateUserStep.
  ///
  /// In en, this message translates to:
  /// **'Update user \"{p0}\"'**
  String sharePlanUpdateUserStep(Object p0);

  /// No description provided for @shrEnabledShare.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get shrEnabledShare;

  /// No description provided for @vaultExportBackupAction.
  ///
  /// In en, this message translates to:
  /// **'Export Backup'**
  String get vaultExportBackupAction;

  /// No description provided for @vaultIgnoredBadge.
  ///
  /// In en, this message translates to:
  /// **'IGNORED'**
  String get vaultIgnoredBadge;

  /// No description provided for @vaultNoteWithValue.
  ///
  /// In en, this message translates to:
  /// **'Note: {p0}'**
  String vaultNoteWithValue(String p0);

  /// No description provided for @vaultUploadedToTruenasSystemWillReboot.
  ///
  /// In en, this message translates to:
  /// **'Uploaded \"{p0}\" to TrueNAS; system will reboot to apply'**
  String vaultUploadedToTruenasSystemWillReboot(String p0);

  /// No description provided for @virtAutostartOnBootLabel.
  ///
  /// In en, this message translates to:
  /// **'Autostart on boot'**
  String get virtAutostartOnBootLabel;

  /// No description provided for @virtBootloaderMode.
  ///
  /// In en, this message translates to:
  /// **'Bootloader'**
  String get virtBootloaderMode;

  /// No description provided for @virtCoresField.
  ///
  /// In en, this message translates to:
  /// **'Cores'**
  String get virtCoresField;

  /// No description provided for @virtDevicesUnit.
  ///
  /// In en, this message translates to:
  /// **'devices'**
  String get virtDevicesUnit;

  /// No description provided for @virtEditConfig.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get virtEditConfig;

  /// No description provided for @virtGlobalLxcSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Global LXC Settings'**
  String get virtGlobalLxcSettingsTitle;

  /// No description provided for @virtMemoryMibField.
  ///
  /// In en, this message translates to:
  /// **'Memory (MiB)'**
  String get virtMemoryMibField;

  /// No description provided for @virtThreadsField.
  ///
  /// In en, this message translates to:
  /// **'Threads'**
  String get virtThreadsField;

  /// No description provided for @virtVcpusField.
  ///
  /// In en, this message translates to:
  /// **'vCPUs'**
  String get virtVcpusField;

  /// No description provided for @vmPlanCloneVmStep.
  ///
  /// In en, this message translates to:
  /// **'Clone VM #{p0} -> {p1}'**
  String vmPlanCloneVmStep(Object p0, Object p1);

  /// No description provided for @vmPlanDeleteVmStep.
  ///
  /// In en, this message translates to:
  /// **'Delete VM #{p0}'**
  String vmPlanDeleteVmStep(Object p0);

  /// No description provided for @vmPlanForceKillContainerStep.
  ///
  /// In en, this message translates to:
  /// **'Force kill container'**
  String get vmPlanForceKillContainerStep;

  /// No description provided for @vmPlanGracefullyStopContainerStep.
  ///
  /// In en, this message translates to:
  /// **'Gracefully stop container'**
  String get vmPlanGracefullyStopContainerStep;

  /// No description provided for @vmPlanUpdateVmStep.
  ///
  /// In en, this message translates to:
  /// **'Update VM #{p0}'**
  String vmPlanUpdateVmStep(Object p0);

  /// No description provided for @accessLockBannerClientReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Inspection Mode is active: you can inspect settings safely, and write actions stay locked until you unlock Full Management from the top bar.'**
  String get accessLockBannerClientReadOnly;

  /// No description provided for @accessLockBannerServerReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Connected with a TrueNAS server read-only account: all write and modification actions are disabled by server permissions. Sign in with an administrator account to make changes.'**
  String get accessLockBannerServerReadOnly;

  /// No description provided for @accessLockBannerServerRbacDenied.
  ///
  /// In en, this message translates to:
  /// **'Your TrueNAS account role does not permit this write operation. Sign in with an administrator account or grant the required role in TrueNAS.'**
  String get accessLockBannerServerRbacDenied;

  /// No description provided for @accessLockBannerApiIncompatible.
  ///
  /// In en, this message translates to:
  /// **'This write operation is locked because the connected TrueNAS API schema differs from PoolDeck\'s expected contract. Use the native TrueNAS WebUI instead.'**
  String get accessLockBannerApiIncompatible;

  /// No description provided for @accessLockBadgeClientReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-Only'**
  String get accessLockBadgeClientReadOnly;

  /// No description provided for @accessLockBadgeServerReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Server Read-Only'**
  String get accessLockBadgeServerReadOnly;

  /// No description provided for @accessLockBadgeServerRbacDenied.
  ///
  /// In en, this message translates to:
  /// **'Role Restricted'**
  String get accessLockBadgeServerRbacDenied;

  /// No description provided for @accessLockBadgeApiIncompatible.
  ///
  /// In en, this message translates to:
  /// **'API Guard Locked'**
  String get accessLockBadgeApiIncompatible;

  /// No description provided for @readOnlyDowngradedUnlockTooltip.
  ///
  /// In en, this message translates to:
  /// **'Server-enforced Read-Only session — click to re-authenticate and unlock Full Management.'**
  String get readOnlyDowngradedUnlockTooltip;

  /// No description provided for @opsRbacScopedOk.
  ///
  /// In en, this message translates to:
  /// **'Role Scope OK'**
  String get opsRbacScopedOk;

  /// No description provided for @opsConnectedWithDelegatedRole.
  ///
  /// In en, this message translates to:
  /// **'Connected with a delegated TrueNAS role: core.get_methods exposes only methods granted to your account. Items marked \"RBAC\" are restricted by role policy rather than incompatible with {p0}.'**
  String opsConnectedWithDelegatedRole(String p0);

  /// No description provided for @sysUpdateSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'System Update Status'**
  String get sysUpdateSheetTitle;

  /// No description provided for @sysUpdateCurrentVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Current Version'**
  String get sysUpdateCurrentVersionLabel;

  /// No description provided for @sysUpdateTargetVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Available Update'**
  String get sysUpdateTargetVersionLabel;

  /// No description provided for @sysUpdateReleaseNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Official Release Notes'**
  String get sysUpdateReleaseNotesTitle;

  /// No description provided for @sysUpdateReleaseNotesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No release notes were returned by TrueNAS for this version.'**
  String get sysUpdateReleaseNotesEmpty;

  /// No description provided for @sysUpdateUpToDateDetail.
  ///
  /// In en, this message translates to:
  /// **'Your TrueNAS appliance is already running the latest official release on its configured update train.'**
  String get sysUpdateUpToDateDetail;

  /// No description provided for @sysUpdateRecheckAction.
  ///
  /// In en, this message translates to:
  /// **'Re-check Updates'**
  String get sysUpdateRecheckAction;

  /// No description provided for @sysUpdatePreviewInstallAction.
  ///
  /// In en, this message translates to:
  /// **'Preview & Install Update'**
  String get sysUpdatePreviewInstallAction;

  /// No description provided for @appEdInspectComposeTitle.
  ///
  /// In en, this message translates to:
  /// **'Inspect Compose: {p0}'**
  String appEdInspectComposeTitle(String p0);

  /// No description provided for @tmSafeCloneReadOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Safe Clone is unavailable while write actions are locked; switch to Full Management with an authorized account to clone snapshots.'**
  String get tmSafeCloneReadOnlyHint;

  /// No description provided for @appUpgradeChangelogTitle.
  ///
  /// In en, this message translates to:
  /// **'Upgrade Changelog'**
  String get appUpgradeChangelogTitle;

  /// No description provided for @fbrMarkdownRendered.
  ///
  /// In en, this message translates to:
  /// **'Rendered'**
  String get fbrMarkdownRendered;

  /// No description provided for @fbrMarkdownSource.
  ///
  /// In en, this message translates to:
  /// **'Raw Source'**
  String get fbrMarkdownSource;

  /// No description provided for @mdPreviewTruncatedNotice.
  ///
  /// In en, this message translates to:
  /// **'Content exceeds safe preview limits (up to {p0} KB) — showing the first section only.'**
  String mdPreviewTruncatedNotice(String p0);

  /// No description provided for @appHubMoreCategories.
  ///
  /// In en, this message translates to:
  /// **'More (+{p0})'**
  String appHubMoreCategories(String p0);

  /// No description provided for @uiScrollLeft.
  ///
  /// In en, this message translates to:
  /// **'Scroll left'**
  String get uiScrollLeft;

  /// No description provided for @uiScrollRight.
  ///
  /// In en, this message translates to:
  /// **'Scroll right'**
  String get uiScrollRight;

  /// No description provided for @actOpenDestination.
  ///
  /// In en, this message translates to:
  /// **'Open {p0}'**
  String actOpenDestination(String p0);

  /// No description provided for @appKeychainDiagnosticHint.
  ///
  /// In en, this message translates to:
  /// **'Ensure your OS keychain service is unlocked and accessible (macOS Keychain Access, Linux Secret Service / gnome-keyring, or Android/Windows credential store), then retry.'**
  String get appKeychainDiagnosticHint;

  /// No description provided for @extStUnsafeSymlinkRejected.
  ///
  /// In en, this message translates to:
  /// **'Store archive rejected: symbolic links are not permitted in external app store ZIP archives.'**
  String get extStUnsafeSymlinkRejected;

  /// No description provided for @extStArchiveSecurityRejected.
  ///
  /// In en, this message translates to:
  /// **'Store archive failed security validation (unsafe path, excessive entries, or decompression limit exceeded).'**
  String get extStArchiveSecurityRejected;

  /// No description provided for @composeRiskBuildDirectiveTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Local host build directive (build:)'**
  String get composeRiskBuildDirectiveTitle;

  /// No description provided for @composeRiskBuildDirectiveDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" declares a local build context{p1}, which can read arbitrary host files or execute build commands on TrueNAS.'**
  String composeRiskBuildDirectiveDesc(Object p0, Object p1);

  /// No description provided for @composeRiskExtendsDirectiveTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: External Compose file inheritance (extends:)'**
  String get composeRiskExtendsDirectiveTitle;

  /// No description provided for @composeRiskExtendsDirectiveDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" uses extends{p1} to inherit external Compose definitions that cannot be fully audited before deployment.'**
  String composeRiskExtendsDirectiveDesc(Object p0, Object p1);

  /// No description provided for @composeRiskWritableVarLogTitle.
  ///
  /// In en, this message translates to:
  /// **'HIGH RISK: Writable host log directory (/var/log)'**
  String get composeRiskWritableVarLogTitle;

  /// No description provided for @composeRiskWritableVarLogDesc.
  ///
  /// In en, this message translates to:
  /// **'Service \"{p0}\" mounts host log directory{p1} without read-only (:ro), allowing containers to tamper with or fill TrueNAS system logs.'**
  String composeRiskWritableVarLogDesc(Object p0, Object p1);

  /// No description provided for @appLogsStreamDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Live log stream disconnected.'**
  String get appLogsStreamDisconnected;

  /// No description provided for @appLogsReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get appLogsReconnect;

  /// No description provided for @bioErrCanceled.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication was canceled.'**
  String get bioErrCanceled;

  /// No description provided for @bioErrNotEnrolled.
  ///
  /// In en, this message translates to:
  /// **'No biometrics or device screen lock is set up on this device. Configure one in system settings first.'**
  String get bioErrNotEnrolled;

  /// No description provided for @bioErrLockedOut.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is temporarily locked after too many attempts. Wait a moment or unlock your device first.'**
  String get bioErrLockedOut;

  /// No description provided for @bioErrUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is currently unavailable on this device.'**
  String get bioErrUnavailable;

  /// No description provided for @shortcutReadOnlyLockedNotice.
  ///
  /// In en, this message translates to:
  /// **'Switched to Read-Only Safe Mode.'**
  String get shortcutReadOnlyLockedNotice;

  /// No description provided for @readOnlyUnlockedNotice.
  ///
  /// In en, this message translates to:
  /// **'Full management mode unlocked'**
  String get readOnlyUnlockedNotice;

  /// No description provided for @tmPolicySavedNotice.
  ///
  /// In en, this message translates to:
  /// **'Updated automatic snapshot policy: {preset}'**
  String tmPolicySavedNotice(String preset);

  /// No description provided for @shortcutServerReadOnlyCannotUnlock.
  ///
  /// In en, this message translates to:
  /// **'This session is enforced read-only by TrueNAS. Sign in with an administrator account to unlock write actions.'**
  String get shortcutServerReadOnlyCannotUnlock;

  /// No description provided for @settingsAppVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'App Version'**
  String get settingsAppVersionLabel;

  /// No description provided for @settingsCheckForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get settingsCheckForUpdates;

  /// No description provided for @settingsCheckingForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get settingsCheckingForUpdates;

  /// No description provided for @settingsUpdateZeroTelemetryNote.
  ///
  /// In en, this message translates to:
  /// **'On-demand only — never checks in the background and sends no device identifiers.'**
  String get settingsUpdateZeroTelemetryNote;

  /// No description provided for @settingsUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You are running the latest PoolDeck release.'**
  String get settingsUpToDate;

  /// No description provided for @settingsUpdateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'PoolDeck Update Available'**
  String get settingsUpdateAvailableTitle;

  /// No description provided for @settingsUpdateAvailableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available on GitHub Releases.'**
  String settingsUpdateAvailableSubtitle(String version);

  /// No description provided for @settingsOpenGithubRelease.
  ///
  /// In en, this message translates to:
  /// **'Open GitHub Release'**
  String get settingsOpenGithubRelease;

  /// No description provided for @settingsUpdatesManagedByPlay.
  ///
  /// In en, this message translates to:
  /// **'Updates are managed by Google Play.'**
  String get settingsUpdatesManagedByPlay;

  /// No description provided for @settingsUpdateRateLimited.
  ///
  /// In en, this message translates to:
  /// **'GitHub rate limit reached. Please try again later.'**
  String get settingsUpdateRateLimited;

  /// No description provided for @settingsUpdateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check for updates. Verify your network connection and try again.'**
  String get settingsUpdateCheckFailed;

  /// No description provided for @settingsUpdateCurrentVersion.
  ///
  /// In en, this message translates to:
  /// **'Installed: {version}'**
  String settingsUpdateCurrentVersion(String version);

  /// No description provided for @settingsUpdateLatestVersion.
  ///
  /// In en, this message translates to:
  /// **'Latest: {version}'**
  String settingsUpdateLatestVersion(String version);

  /// No description provided for @settingsUpdatePublishedAt.
  ///
  /// In en, this message translates to:
  /// **'Published: {date}'**
  String settingsUpdatePublishedAt(String date);

  /// No description provided for @settingsUpdateReleaseNotes.
  ///
  /// In en, this message translates to:
  /// **'Release Notes'**
  String get settingsUpdateReleaseNotes;

  /// No description provided for @wireJobStateDetached.
  ///
  /// In en, this message translates to:
  /// **'HANDED OFF'**
  String get wireJobStateDetached;

  /// No description provided for @jobProgressRunInBackground.
  ///
  /// In en, this message translates to:
  /// **'Run in Background'**
  String get jobProgressRunInBackground;

  /// No description provided for @jobProgressViewBackgroundJobs.
  ///
  /// In en, this message translates to:
  /// **'View Background Jobs'**
  String get jobProgressViewBackgroundJobs;

  /// No description provided for @jobProgressCopyErrorDetail.
  ///
  /// In en, this message translates to:
  /// **'Copy error detail'**
  String get jobProgressCopyErrorDetail;

  /// No description provided for @jobProgressFailedGenericDetail.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS reported a failure without additional details. Open Background Jobs for full task logs.'**
  String get jobProgressFailedGenericDetail;

  /// No description provided for @jobProgressDetachedNotice.
  ///
  /// In en, this message translates to:
  /// **'This task was handed off to TrueNAS in the background (or finished quickly). Check Activity Center → Background Jobs to confirm the final outcome.'**
  String get jobProgressDetachedNotice;

  /// No description provided for @jobMovedToBackgroundToast.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" is running in the TrueNAS background. Check Activity Center → Background Jobs for progress.'**
  String jobMovedToBackgroundToast(String title);

  /// No description provided for @jobBackgroundCompletedToast.
  ///
  /// In en, this message translates to:
  /// **'Background task \"{title}\" completed.'**
  String jobBackgroundCompletedToast(String title);

  /// No description provided for @jobBackgroundFinishedCheckToast.
  ///
  /// In en, this message translates to:
  /// **'Background task \"{title}\" finished or was handed off. Check Background Jobs for details.'**
  String jobBackgroundFinishedCheckToast(String title);

  /// No description provided for @jobScrubDispatchedToast.
  ///
  /// In en, this message translates to:
  /// **'Started online ZFS scrub on pool \"{poolName}\" in the background.'**
  String jobScrubDispatchedToast(String poolName);

  /// No description provided for @uiScrollForMore.
  ///
  /// In en, this message translates to:
  /// **'Scroll for more'**
  String get uiScrollForMore;

  /// No description provided for @bannerAuthFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved credentials rejected by TrueNAS'**
  String get bannerAuthFailedTitle;

  /// No description provided for @bannerUpdateCredentialsAction.
  ///
  /// In en, this message translates to:
  /// **'Update Credentials'**
  String get bannerUpdateCredentialsAction;

  /// No description provided for @tofuMismatchMitmRisk.
  ///
  /// In en, this message translates to:
  /// **'If you did NOT just reinstall TrueNAS or replace its certificate, do NOT continue — someone on the network may be impersonating your NAS.'**
  String get tofuMismatchMitmRisk;

  /// No description provided for @tofuFingerprintCopied.
  ///
  /// In en, this message translates to:
  /// **'Certificate fingerprint copied.'**
  String get tofuFingerprintCopied;

  /// No description provided for @connHostRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please enter the LAN IP or hostname.'**
  String get connHostRequiredError;

  /// No description provided for @connPasswordRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please enter your password.'**
  String get connPasswordRequiredError;

  /// No description provided for @connApiKeyRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please enter an API key.'**
  String get connApiKeyRequiredError;

  /// No description provided for @acctGroupNameRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please enter a group name.'**
  String get acctGroupNameRequiredError;

  /// No description provided for @acctInvalidGidError.
  ///
  /// In en, this message translates to:
  /// **'GID must be a positive integer (e.g. 3000).'**
  String get acctInvalidGidError;

  /// No description provided for @catFieldHintAdminPwd.
  ///
  /// In en, this message translates to:
  /// **'Auto-generated login password — reveal and copy it now, or enter your own password.'**
  String get catFieldHintAdminPwd;

  /// No description provided for @catAdditionalMountRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'This app requires at least one host folder mount before installation.'**
  String get catAdditionalMountRequiredHint;

  /// No description provided for @catAdditionalMountRequiredError.
  ///
  /// In en, this message translates to:
  /// **'Please add at least one folder mount.'**
  String get catAdditionalMountRequiredError;

  /// No description provided for @healthOfflineStaleTitle.
  ///
  /// In en, this message translates to:
  /// **'Showing Offline Cached Snapshot'**
  String get healthOfflineStaleTitle;

  /// No description provided for @healthOfflineStaleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to refresh live pool, drive, and alert status.'**
  String get healthOfflineStaleSubtitle;

  /// No description provided for @healthAllGoodWithInfoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pools and drives are healthy · {count} general notice(s) to review.'**
  String healthAllGoodWithInfoSubtitle(int count);

  /// No description provided for @guardrailSessionReadOnlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Session Read-Only'**
  String get guardrailSessionReadOnlyLabel;

  /// No description provided for @diskHealthBadgeRemoved.
  ///
  /// In en, this message translates to:
  /// **'Drive Removed'**
  String get diskHealthBadgeRemoved;

  /// No description provided for @diskHealthBadgeOffline.
  ///
  /// In en, this message translates to:
  /// **'Drive Offline'**
  String get diskHealthBadgeOffline;

  /// No description provided for @bayIoErrorsCompact.
  ///
  /// In en, this message translates to:
  /// **'R:{r} W:{w} C:{c}'**
  String bayIoErrorsCompact(int r, int w, int c);

  /// No description provided for @datasetCompressionLabel.
  ///
  /// In en, this message translates to:
  /// **'Compression: {val}'**
  String datasetCompressionLabel(String val);

  /// No description provided for @lxcBridgeAutoLabel.
  ///
  /// In en, this message translates to:
  /// **'Automatic (Managed Bridge)'**
  String get lxcBridgeAutoLabel;

  /// No description provided for @tmLabelAsciiHint.
  ///
  /// In en, this message translates to:
  /// **'Optional English note (e.g. before-cleanup)'**
  String get tmLabelAsciiHint;

  /// No description provided for @tmLabelNonAsciiNotice.
  ///
  /// In en, this message translates to:
  /// **'ZFS snapshot names support ASCII letters, digits, \'-\' and \'_\' only; non-ASCII characters are ignored.'**
  String get tmLabelNonAsciiNotice;

  /// No description provided for @auditBaselineApplicableCount.
  ///
  /// In en, this message translates to:
  /// **'Home Baseline ({applicable}/{total})'**
  String auditBaselineApplicableCount(int applicable, int total);

  /// No description provided for @nicLinkStateUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get nicLinkStateUnknown;

  /// No description provided for @sec2faStep2PlaceholderTitle.
  ///
  /// In en, this message translates to:
  /// **'Step 2: Scan QR Code & Verify 6-Digit Code'**
  String get sec2faStep2PlaceholderTitle;

  /// No description provided for @sec2faStep2PlaceholderBody.
  ///
  /// In en, this message translates to:
  /// **'Complete Step 1 first to generate your personal secret, then scan it in your authenticator app before enabling global 2FA.'**
  String get sec2faStep2PlaceholderBody;

  /// No description provided for @serverSwitcherDangerPowerSection.
  ///
  /// In en, this message translates to:
  /// **'Host Power Actions (Reboot / Shutdown)'**
  String get serverSwitcherDangerPowerSection;

  /// No description provided for @alertLocalizedSystemUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'A TrueNAS system update is available. Open System → Update to review and install.'**
  String get alertLocalizedSystemUpdateAvailable;

  /// No description provided for @alertLocalizedPoolDegraded.
  ///
  /// In en, this message translates to:
  /// **'Storage pool \"{pool}\" is DEGRADED — one or more drives are missing or unhealthy. Data is still readable, but redundancy is reduced; replace the affected drive promptly.'**
  String alertLocalizedPoolDegraded(String pool);

  /// No description provided for @alertLocalizedDemoScrubPending.
  ///
  /// In en, this message translates to:
  /// **'Monthly data health check (ZFS scrub) has not run for pool \"{pool}\" in over 30 days.'**
  String alertLocalizedDemoScrubPending(String pool);

  /// No description provided for @alertLocalizedDemoSmartTemp.
  ///
  /// In en, this message translates to:
  /// **'Drive {disk} reported elevated temperature or SMART health warnings. Inspect drive details and back up important data.'**
  String alertLocalizedDemoSmartTemp(String disk);

  /// No description provided for @catHostNetworkingPlainHint.
  ///
  /// In en, this message translates to:
  /// **'Uses the NAS host network directly (shares NAS IP & ports)'**
  String get catHostNetworkingPlainHint;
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

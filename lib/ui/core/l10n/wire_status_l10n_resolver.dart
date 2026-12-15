import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/ui/core/l10n/l10n_message_resolver.dart';

/// ARB-backed localization helpers for wire-level TrueNAS status codes,
/// middleware job descriptions, validation strings, connection errors, and
/// scrub schedule strings. Contains zero hardcoded CJK literals.
extension PoolDeckWireStatusL10n on AppLocalizations {
  String localizeAppState(String state) {
    return switch (state.toUpperCase()) {
      'RUNNING' => wireAppStateRunning,
      'STOPPED' => wireAppStateStopped,
      'DEPLOYING' => wireAppStateDeploying,
      'CRASHED' => wireAppStateCrashed,
      _ => state,
    };
  }

  String localizeDiskStatus(String status) {
    return switch (status.toUpperCase()) {
      'ONLINE' => wireDiskStatusOnline,
      'DEGRADED' => wireDiskStatusDegraded,
      'FAULTED' => wireDiskStatusFaulted,
      'OFFLINE' => wireDiskStatusOffline,
      'REMOVED' => wireDiskStatusRemoved,
      'UNAVAIL' => wireDiskStatusUnavail,
      _ => status,
    };
  }

  String localizeUpsMode(String mode) {
    return switch (mode.toUpperCase()) {
      'MASTER' => wireUpsModeMaster,
      'SLAVE' => wireUpsModeSlave,
      '' => wireUpsModeOk,
      _ => mode,
    };
  }

  String localizeJobState(String state) {
    return switch (state.toUpperCase()) {
      'WAITING' => wireJobStateWaiting,
      'RUNNING' => wireJobStateRunning,
      'SUCCESS' => wireJobStateSuccess,
      'FAILED' => wireJobStateFailed,
      'ABORTED' => wireJobStateAborted,
      _ => state,
    };
  }

  String localizeCuratedClientHint(String templateId, String fallbackEn) {
    return switch (templateId) {
      'tailscale' => wireClientHintTailscale,
      'zerotier' => wireClientHintZerotier,
      'immich' => wireClientHintImmich,
      'jellyfin' => wireClientHintJellyfin,
      'syncthing' => wireClientHintSyncthing,
      'filebrowser' => wireClientHintFilebrowser,
      'qbittorrent' => wireClientHintQbittorrent,
      'openlist' => wireClientHintOpenlist,
      _ => fallbackEn,
    };
  }

  String localizeConnectionError(String raw) {
    final classified = DomainMessageLocalizer.classifyErrorString(raw);
    if (classified.code != AuthFailureCode.unknown) {
      return resolveMessage(
        DomainMessageLocalizer.authFailureMessage(
          classified.code,
          version: classified.detectedVersion,
          fallbackRaw: raw,
        ),
      );
    }
    return raw;
  }

  String localizeJobDescription(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return raw;
    final readySpace =
        RegExp(r'^Shared space "(.+)" is ready to use!$').firstMatch(trimmed);
    if (readySpace != null) {
      return wireJobDescSpaceReady(readySpace[1]!);
    }
    final granting = RegExp(
      r'^Granting app service account \(UID (\d+)\) access to (.+)\.\.\.$',
    ).firstMatch(trimmed);
    if (granting != null) {
      return wireJobDescGrantingAcl(granting[1]!, granting[2]!);
    }
    if (trimmed.startsWith('Creating dataset ')) {
      return wireJobDescCreatingDataset(
        trimmed.substring('Creating dataset '.length),
      );
    }
    if (trimmed.startsWith('Applying family permissions')) {
      return wireJobDescApplyingPerms;
    }
    if (trimmed.startsWith('Publishing SMB share ')) {
      return wireJobDescPublishingSmb(
        trimmed.substring('Publishing SMB share '.length),
      );
    }
    if (trimmed.startsWith('Enabling SMB file sharing service')) {
      return wireJobDescEnablingSmb;
    }
    if (trimmed == 'Requested configuration applied') {
      return wireJobDescConfigApplied;
    }
    if (trimmed.startsWith('Configuring daily Time-Machine snapshots')) {
      return wireJobDescConfiguringSnaps;
    }
    return raw;
  }

  String _friendlyVdevName(String vdev) => switch (vdev.toUpperCase()) {
        'MIRROR' => vdevFriendlyMirror,
        'RAIDZ1' => vdevFriendlyRaidz1,
        'RAIDZ2' => vdevFriendlyRaidz2,
        'STRIPE' => vdevFriendlyStripe,
        _ => vdev,
      };

  String localizeValidationError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('pool name cannot be empty')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.poolNameEmpty,
        ),
      );
    }
    if (lower.contains('pool name must start with a letter')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.poolNameInvalid,
        ),
      );
    }
    final poolExistsMatch =
        RegExp(r'^A storage pool named "(.+)" already exists\.$')
            .firstMatch(raw);
    if (poolExistsMatch != null) {
      return wireValPoolExists(poolExistsMatch[1]!);
    }
    final minDriveMatch =
        RegExp(r'^([A-Z0-9]+) requires at least (\d+) drive').firstMatch(raw);
    if (minDriveMatch != null) {
      return wireValMinDrives(
        _friendlyVdevName(minDriveMatch[1]!),
        minDriveMatch[2]!,
      );
    }
    if (lower.contains('select at least')) {
      return wireValSelectAtLeast;
    }
    if (lower.contains('space name cannot be empty')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.spaceNameEmpty,
        ),
      );
    }
    if (lower.contains('use letters, numbers, spaces') ||
        lower.contains('space name must contain at least one letter')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.spaceNameInvalid,
        ),
      );
    }
    final dupSpace =
        RegExp(r'^A shared space named "(.+)" already exists\.$')
            .firstMatch(raw);
    if (dupSpace != null) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.spaceNameDuplicate,
          detail: dupSpace[1],
        ),
      );
    }
    if (raw.contains('Host port must be between')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.hostPortInvalid,
        ),
      );
    }
    final portMatch =
        RegExp(r'^Port (\d+) is already used by another TrueNAS app\.$')
            .firstMatch(raw);
    if (portMatch != null) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.hostPortInUse,
          detail: portMatch[1],
        ),
      );
    }
    if (raw.contains('valid Tailscale Auth Key')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.tailscaleKeyInvalid,
        ),
      );
    }
    if (raw.contains('16-character ZeroTier Network ID')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.zerotierIdInvalid,
        ),
      );
    }
    if (lower.contains('app name cannot be empty')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.appNameEmpty,
        ),
      );
    }
    if (lower.contains('lowercase letters') && lower.contains('hyphens')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.appNameInvalid,
        ),
      );
    }
    if (raw.contains('must start with /mnt/')) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          ValidationFailureCode.mountPathInvalid,
        ),
      );
    }
    if (raw.contains(
      'Blocked automatic ACL mutation on Read-Only Protected dataset',
    )) {
      return wireValBlockedProtectedAcl;
    }
    if (raw.contains('Container mount path must be an absolute path')) {
      return wireValContainerPathAbsolute;
    }
    final dupMount =
        RegExp(r'^Duplicate container mount path "(.+)"\.$').firstMatch(raw);
    if (dupMount != null) {
      return wireValDuplicateContainerMount(dupMount[1]!);
    }
    return raw;
  }

  /// Formats TrueNAS scrub schedules (`Day 15 at 02:00`, `Weekday 7 at 00:00`,
  /// `Daily at 02:00`) cleanly using generated ARB strings.
  String formatScrubSchedule(String raw) {
    final trimmed = raw.trim();
    final dayMatch =
        RegExp(r'^Day\s+(\d+)\s+at\s+([0-9:]+)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (dayMatch != null) {
      return wireScrubMonthly(dayMatch[1]!, dayMatch[2]!);
    }
    final weekdayMatch =
        RegExp(r'^Weekday\s+(\d+)\s+at\s+([0-9:]+)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (weekdayMatch != null) {
      final d = int.tryParse(weekdayMatch[1] ?? '') ?? 7;
      final dayName = switch (d) {
        1 => weekdayMon,
        2 => weekdayTue,
        3 => weekdayWed,
        4 => weekdayThu,
        5 => weekdayFri,
        6 => weekdaySat,
        _ => weekdaySun,
      };
      return wireScrubWeekly(dayName, weekdayMatch[2]!);
    }
    final dailyMatch =
        RegExp(r'^Daily\s+at\s+([0-9:]+)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (dailyMatch != null) {
      return wireScrubDaily(dailyMatch[1]!);
    }
    return trimmed;
  }
}

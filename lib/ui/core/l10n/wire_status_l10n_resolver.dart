import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/alert_text_sanitizer.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/transport_models.dart';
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
      'DETACHED' => wireJobStateDetached,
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

  /// Resolves a [TrueNasJobProgress] status line, preferring its typed
  /// [TrueNasJobProgress.descriptionMessage] (for PoolDeck-authored workflow
  /// steps) and falling back to [localizeJobDescription] for raw TrueNAS
  /// middleware wire strings.
  String resolveJobProgressDescription(TrueNasJobProgress job) {
    final msg = job.descriptionMessage;
    if (msg != null) return resolveMessage(msg);
    return localizeJobDescription(job.description ?? '');
  }

  /// Localizes raw TrueNAS middleware wire job status strings.
  String localizeJobDescription(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return raw;
    if (trimmed == 'Requested configuration applied') {
      return wireJobDescConfigApplied;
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
    final mappedCode = _matchValidationFailureCode(raw, lower);
    if (mappedCode != null) {
      return resolveMessage(
        DomainMessageLocalizer.validationFailureMessage(
          mappedCode.code,
          detail: mappedCode.detail,
        ),
      );
    }
    final poolExistsMatch =
        RegExp(r'^A storage pool named "(.+)" already exists\.$')
            .firstMatch(raw);
    if (poolExistsMatch != null) return wireValPoolExists(poolExistsMatch[1]!);
    final minDriveMatch =
        RegExp(r'^([A-Z0-9]+) requires at least (\d+) drive').firstMatch(raw);
    if (minDriveMatch != null) {
      return wireValMinDrives(
        _friendlyVdevName(minDriveMatch[1]!),
        minDriveMatch[2]!,
      );
    }
    if (lower.contains('select at least')) return wireValSelectAtLeast;
    if (raw.contains(
      'Blocked automatic ACL mutation on Read-Only Protected dataset',
    )) {
      return wireValBlockedProtectedAcl;
    }
    if (raw.contains('Container mount path must be an absolute path')) {
      return wireValContainerPathAbsolute;
    }
    if (raw.contains('At least one host folder mount is required')) {
      return catAdditionalMountRequiredError;
    }
    final dupMount =
        RegExp(r'^Duplicate container mount path "(.+)"\.$').firstMatch(raw);
    if (dupMount != null) return wireValDuplicateContainerMount(dupMount[1]!);
    return raw;
  }

  ({ValidationFailureCode code, String? detail})? _matchValidationFailureCode(
    String raw,
    String lower,
  ) {
    if (lower.contains('pool name cannot be empty')) {
      return (code: ValidationFailureCode.poolNameEmpty, detail: null);
    }
    if (lower.contains('pool name must start with a letter')) {
      return (code: ValidationFailureCode.poolNameInvalid, detail: null);
    }
    if (lower.contains('space name cannot be empty')) {
      return (code: ValidationFailureCode.spaceNameEmpty, detail: null);
    }
    if (lower.contains('use letters, numbers, spaces') ||
        lower.contains('space name must contain at least one letter')) {
      return (code: ValidationFailureCode.spaceNameInvalid, detail: null);
    }
    final dupSpace =
        RegExp(r'^A shared space named "(.+)" already exists\.$')
            .firstMatch(raw);
    if (dupSpace != null) {
      return (code: ValidationFailureCode.spaceNameDuplicate, detail: dupSpace[1]);
    }
    if (raw.contains('Host port must be between')) {
      return (code: ValidationFailureCode.hostPortInvalid, detail: null);
    }
    final portMatch =
        RegExp(r'^Port (\d+) is already used by another TrueNAS app\.$')
            .firstMatch(raw);
    if (portMatch != null) {
      return (code: ValidationFailureCode.hostPortInUse, detail: portMatch[1]);
    }
    if (raw.contains('valid Tailscale Auth Key')) {
      return (code: ValidationFailureCode.tailscaleKeyInvalid, detail: null);
    }
    if (raw.contains('16-character ZeroTier Network ID')) {
      return (code: ValidationFailureCode.zerotierIdInvalid, detail: null);
    }
    if (lower.contains('app name cannot be empty')) {
      return (code: ValidationFailureCode.appNameEmpty, detail: null);
    }
    if (lower.contains('lowercase letters') && lower.contains('hyphens')) {
      return (code: ValidationFailureCode.appNameInvalid, detail: null);
    }
    if (raw.contains('must start with /mnt/')) {
      return (code: ValidationFailureCode.mountPathInvalid, detail: null);
    }
    return null;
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

  /// Sanitizes and localizes common TrueNAS & demo alerts cleanly in the UI
  /// layer so both English and Chinese modes stay readable with zero HTML.
  String localizeAlertMessage(AlertDto alert) {
    final raw = alert.formatted.trim().isNotEmpty
        ? alert.formatted
        : alert.klass;
    return localizeAlertText(rawText: raw, klass: alert.klass);
  }

  String localizeAlertText({
    required String rawText,
    String klass = '',
  }) {
    final clean = AlertTextSanitizer.toPlainMultiline(rawText);
    if (clean.isEmpty) return '';
    final lower = clean.toLowerCase();
    final upperKlass = klass.trim().toUpperCase();

    if (upperKlass == 'HASUPDATE' ||
        lower.contains('system update is available') ||
        lower.contains('a new update is available')) {
      return alertLocalizedSystemUpdateAvailable;
    }

    if (upperKlass == 'VOLUMESTATUS' ||
        (lower.contains('pool') && lower.contains('degraded'))) {
      final degradedMatch = RegExp(
        r'''pool\s+['"“]?([A-Za-z0-9._-]+)['"”]?\s+(?:state\s+is|is)\s+DEGRADED''',
        caseSensitive: false,
      ).firstMatch(clean);
      if (degradedMatch != null) {
        return alertLocalizedPoolDegraded(degradedMatch.group(1)!);
      }
    }

    if (upperKlass == 'SCRUBNOTICE' ||
        (lower.contains('scrub') && lower.contains('has not run'))) {
      final scrubMatch = RegExp(
        r'''pool\s+['"“]?([A-Za-z0-9._-]+)['"”]?''',
        caseSensitive: false,
      ).firstMatch(clean);
      if (scrubMatch != null) {
        return alertLocalizedDemoScrubPending(scrubMatch.group(1)!);
      }
    }

    if (upperKlass == 'SMART' ||
        (lower.contains('drive ') &&
            (lower.contains('°c') ||
                lower.contains('temperature') ||
                lower.contains('smart')))) {
      final diskMatch = RegExp(
        r'\b(?:drive|disk)\s+(?:/dev/)?([A-Za-z0-9._-]+)\b',
        caseSensitive: false,
      ).firstMatch(clean);
      if (diskMatch != null &&
          (lower.contains('°c') ||
              lower.contains('temperature') ||
              lower.contains('smart') ||
              lower.contains('evening backup'))) {
        return alertLocalizedDemoSmartTemp(diskMatch.group(1)!);
      }
    }

    return clean;
  }
}

/// Single-source-of-truth domain naming markers, typed failure codes, and
/// exhaustive bilingual localizers.
///
/// Using sealed classes and enums with exhaustive Dart 3 `switch` expressions
/// ensures that adding any new guardrail reason, auth failure, or validation
/// failure without a Chinese translation is a compile-time error.
library;

import 'package:pooldeck/domain/models/localized_message.dart';

/// Marker embedded in dataset/SMB comments to identify PoolDeck-managed spaces.
const String kPoolDeckManagedMarker = '[PoolDeck]';

/// Canonical suffix marker used by Time Machine Safe Clone Recovery datasets,
/// e.g. `tank/photos-restore-20261209-141022`.
const String kPoolDeckRestoreCloneMarker = '-restore-';

/// Single authoritative check deciding whether [datasetName] is a PoolDeck
/// Time Machine temporary recovery clone.
bool isPoolDeckRestoreCloneDatasetName(String datasetName) =>
    datasetName.contains(kPoolDeckRestoreCloneMarker);

/// Single authoritative check deciding whether [datasetName] belongs to
/// TrueNAS internal system/apps datasets (`ix-apps`, `.system`, `boot-pool`,
/// `ix-applications`). These are always read-only protected and isolated into
/// the bottom collapsible System Internal Datasets group in All-Datasets views.
bool isSystemInternalDatasetName(String datasetName) {
  final lower = datasetName.toLowerCase();
  return lower.contains('/ix-apps') ||
      lower.endsWith('ix-apps') ||
      lower.contains('/ix-applications') ||
      lower.contains('/.system') ||
      lower.startsWith('ix-') ||
      lower.startsWith('boot-pool');
}

/// Typed authentication and connection failure reasons rendered via exhaustive
/// `switch` rather than ad-hoc English substring guessing.
enum AuthFailureCode {
  invalidCredentials,
  apiKeyRejected,
  unsupportedTrueNasVersion,
  permissionDenied,
  connectionRefused,
  networkTimeout,
  hostLookupFailed,
  tlsHandshakeFailed,
  noSavedApiKey,
  unknown,
}

/// Typed validation failure codes emitted by wizard use cases.
enum ValidationFailureCode {
  poolNameEmpty,
  poolNameInvalid,
  poolDisksInsufficient,
  spaceNameEmpty,
  spaceNameInvalid,
  spaceNameDuplicate,
  appNameEmpty,
  appNameInvalid,
  hostPortInvalid,
  hostPortInUse,
  mountPathInvalid,
  tailscaleKeyInvalid,
  zerotierIdInvalid,
  usernameInvalid,
  passwordTooShort,
  passwordMismatch,
  invalidUrl,
}

/// Exhaustive sealed hierarchy of Read-Only Safety Guardrail reasons so UI
/// cards render crisp localized explanations without regex-matching English.
sealed class GuardrailReasonCode {
  const GuardrailReasonCode();

  LocalizedMessage toMessage() {
    return switch (this) {
      SpecialVdevReason() =>
        const LocalizedMessage(DomainModelL10nKey.guardrailReasonSpecialVdev),
      DedupVdevReason() =>
        const LocalizedMessage(DomainModelL10nKey.guardrailReasonDedupVdev),
      DraidTopologyReason(:final vdevType) => LocalizedMessage(
          DomainModelL10nKey.guardrailReasonDraidTopology,
          {'p0': vdevType},
        ),
      MixedDataVdevTypesReason(:final types) => LocalizedMessage(
          DomainModelL10nKey.guardrailReasonMixedDataVdevs,
          {'p0': types.join(', ')},
        ),
      BlockZvolReason() =>
        const LocalizedMessage(DomainModelL10nKey.guardrailReasonBlockZvol),
      SystemInternalDatasetReason() => const LocalizedMessage(
          DomainModelL10nKey.guardrailReasonSystemInternal,
        ),
      EncryptedLockedReason() => const LocalizedMessage(
          DomainModelL10nKey.guardrailReasonEncryptedLocked,
        ),
      PosixAclReason() =>
        const LocalizedMessage(DomainModelL10nKey.guardrailReasonPosixAcl),
      ComplexAceCountReason(:final count) => LocalizedMessage(
          DomainModelL10nKey.guardrailReasonComplexAceCount,
          {'p0': '$count'},
        ),
      DenyAceReason() =>
        const LocalizedMessage(DomainModelL10nKey.guardrailReasonDenyAce),
      CustomInheritanceFlagsReason() => const LocalizedMessage(
          DomainModelL10nKey.guardrailReasonCustomInheritance,
        ),
      ExternalDirectoryIdentityReason(:final principal) => LocalizedMessage(
          DomainModelL10nKey.guardrailReasonExternalDirIdentity,
          {'p0': principal},
        ),
      DirectoryServiceUidReason(:final id) => LocalizedMessage(
          DomainModelL10nKey.guardrailReasonDirServiceUid,
          {'p0': '$id'},
        ),
      ExternalServiceGroupReason(:final gid, :final isApps) => isApps
          ? const LocalizedMessage(
              DomainModelL10nKey.guardrailReasonExternalServiceGroupApps,
            )
          : LocalizedMessage(
              DomainModelL10nKey.guardrailReasonExternalServiceGroupGid,
              {'p0': '$gid'},
            ),
      ExternalServiceUserReason(:final uid, :final isApps) => isApps
          ? const LocalizedMessage(
              DomainModelL10nKey.guardrailReasonExternalServiceUserApps,
            )
          : LocalizedMessage(
              DomainModelL10nKey.guardrailReasonExternalServiceUserUid,
              {'p0': '$uid'},
            ),
    };
  }

  String toEnglish() {
    return switch (this) {
      SpecialVdevReason() => 'Contains ZFS SPECIAL metadata vdev',
      DedupVdevReason() => 'Contains ZFS DEDUP vdev',
      DraidTopologyReason(:final vdevType) =>
        'Uses advanced dRAID topology ($vdevType)',
      MixedDataVdevTypesReason(:final types) =>
        'Mixed data vdev types detected (${types.join(', ')})',
      BlockZvolReason() =>
        'Block storage volume (ZVOL) — manage in Storage or VM settings',
      SystemInternalDatasetReason() =>
        'TrueNAS internal system dataset (e.g. ix-apps / .system) — read-only protected',
      EncryptedLockedReason() => 'Encrypted dataset is currently locked',
      PosixAclReason() =>
        'Uses POSIX/Linux permissions (commonly app or system data) — manage in native TrueNAS WebUI',
      ComplexAceCountReason(:final count) =>
        'Contains $count custom ACL entries (exceeds simplified matrix)',
      DenyAceReason() => 'Contains explicit DENY ACL rule',
      CustomInheritanceFlagsReason() =>
        'Contains custom NFSv4 inheritance flags',
      ExternalDirectoryIdentityReason(:final principal) =>
        'References external AD/LDAP identity ($principal)',
      DirectoryServiceUidReason(:final id) =>
        'References directory-service UID/GID ($id)',
      ExternalServiceGroupReason(:final gid, :final isApps) =>
        'Contains custom/service group ACL (${isApps ? 'apps (GID 568)' : 'GID $gid'}) — protected to avoid breaking apps or shares',
      ExternalServiceUserReason(:final uid, :final isApps) =>
        'Contains service or non-family user ACL (${isApps ? 'apps (UID 568)' : 'UID $uid'}) — protected to avoid breaking apps',
    };
  }
}

final class SpecialVdevReason extends GuardrailReasonCode {
  const SpecialVdevReason();
  @override
  bool operator ==(Object other) => other is SpecialVdevReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class DedupVdevReason extends GuardrailReasonCode {
  const DedupVdevReason();
  @override
  bool operator ==(Object other) => other is DedupVdevReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class DraidTopologyReason extends GuardrailReasonCode {
  const DraidTopologyReason(this.vdevType);
  final String vdevType;
  @override
  bool operator ==(Object other) =>
      other is DraidTopologyReason && other.vdevType == vdevType;
  @override
  int get hashCode => Object.hash(runtimeType, vdevType);
}

final class MixedDataVdevTypesReason extends GuardrailReasonCode {
  const MixedDataVdevTypesReason(this.types);
  final List<String> types;
  @override
  bool operator ==(Object other) =>
      other is MixedDataVdevTypesReason &&
      other.types.join(',') == types.join(',');
  @override
  int get hashCode => Object.hash(runtimeType, types.join(','));
}

final class BlockZvolReason extends GuardrailReasonCode {
  const BlockZvolReason();
  @override
  bool operator ==(Object other) => other is BlockZvolReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class SystemInternalDatasetReason extends GuardrailReasonCode {
  const SystemInternalDatasetReason();
  @override
  bool operator ==(Object other) => other is SystemInternalDatasetReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class EncryptedLockedReason extends GuardrailReasonCode {
  const EncryptedLockedReason();
  @override
  bool operator ==(Object other) => other is EncryptedLockedReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class PosixAclReason extends GuardrailReasonCode {
  const PosixAclReason();
  @override
  bool operator ==(Object other) => other is PosixAclReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class ComplexAceCountReason extends GuardrailReasonCode {
  const ComplexAceCountReason(this.count);
  final int count;
  @override
  bool operator ==(Object other) =>
      other is ComplexAceCountReason && other.count == count;
  @override
  int get hashCode => Object.hash(runtimeType, count);
}

final class DenyAceReason extends GuardrailReasonCode {
  const DenyAceReason();
  @override
  bool operator ==(Object other) => other is DenyAceReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class CustomInheritanceFlagsReason extends GuardrailReasonCode {
  const CustomInheritanceFlagsReason();
  @override
  bool operator ==(Object other) => other is CustomInheritanceFlagsReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class ExternalDirectoryIdentityReason extends GuardrailReasonCode {
  const ExternalDirectoryIdentityReason(this.principal);
  final String principal;
  @override
  bool operator ==(Object other) =>
      other is ExternalDirectoryIdentityReason && other.principal == principal;
  @override
  int get hashCode => Object.hash(runtimeType, principal);
}

final class DirectoryServiceUidReason extends GuardrailReasonCode {
  const DirectoryServiceUidReason(this.id);
  final int id;
  @override
  bool operator ==(Object other) =>
      other is DirectoryServiceUidReason && other.id == id;
  @override
  int get hashCode => Object.hash(runtimeType, id);
}

final class ExternalServiceGroupReason extends GuardrailReasonCode {
  const ExternalServiceGroupReason(this.gid, {required this.isApps});
  final int gid;
  final bool isApps;
  @override
  bool operator ==(Object other) =>
      other is ExternalServiceGroupReason &&
      other.gid == gid &&
      other.isApps == isApps;
  @override
  int get hashCode => Object.hash(runtimeType, gid, isApps);
}

final class ExternalServiceUserReason extends GuardrailReasonCode {
  const ExternalServiceUserReason(this.uid, {required this.isApps});
  final int uid;
  final bool isApps;
  @override
  bool operator ==(Object other) =>
      other is ExternalServiceUserReason &&
      other.uid == uid &&
      other.isApps == isApps;
  @override
  int get hashCode => Object.hash(runtimeType, uid, isApps);
}

/// Exhaustive localized rendering for typed auth/validation failures and
/// TrueNAS schedule strings.
class DomainMessageLocalizer {
  const DomainMessageLocalizer._();

  static LocalizedMessage authFailureMessage(
    AuthFailureCode code, {
    String? version,
    String? fallbackRaw,
  }) {
    return switch (code) {
      AuthFailureCode.invalidCredentials =>
        const LocalizedMessage(DomainModelL10nKey.authErrInvalidCredentials),
      AuthFailureCode.apiKeyRejected =>
        const LocalizedMessage(DomainModelL10nKey.authErrApiKeyRejected),
      AuthFailureCode.unsupportedTrueNasVersion => version != null &&
              version.isNotEmpty
          ? LocalizedMessage(
              DomainModelL10nKey.authErrUnsupportedVersion,
              {'p0': version},
            )
          : const LocalizedMessage(
              DomainModelL10nKey.authErrUnsupportedNoEndpoint,
            ),
      AuthFailureCode.permissionDenied =>
        const LocalizedMessage(DomainModelL10nKey.authErrPermissionDenied),
      AuthFailureCode.connectionRefused =>
        const LocalizedMessage(DomainModelL10nKey.authErrConnectionRefused),
      AuthFailureCode.networkTimeout =>
        const LocalizedMessage(DomainModelL10nKey.authErrNetworkTimeout),
      AuthFailureCode.hostLookupFailed =>
        const LocalizedMessage(DomainModelL10nKey.authErrHostLookupFailed),
      AuthFailureCode.tlsHandshakeFailed =>
        const LocalizedMessage(DomainModelL10nKey.authErrTlsHandshakeFailed),
      AuthFailureCode.noSavedApiKey =>
        const LocalizedMessage(DomainModelL10nKey.authErrNoSavedApiKey),
      AuthFailureCode.unknown => fallbackRaw != null && fallbackRaw.isNotEmpty
          ? LocalizedMessage.literal(fallbackRaw)
          : const LocalizedMessage(DomainModelL10nKey.authErrUnknownFallback),
    };
  }

  static LocalizedMessage validationFailureMessage(
    ValidationFailureCode code, {
    String? detail,
  }) {
    return switch (code) {
      ValidationFailureCode.poolNameEmpty =>
        const LocalizedMessage(DomainModelL10nKey.valErrPoolNameEmpty),
      ValidationFailureCode.poolNameInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrPoolNameInvalid),
      ValidationFailureCode.poolDisksInsufficient =>
        detail != null && detail.isNotEmpty
            ? LocalizedMessage(
                DomainModelL10nKey.valErrPoolDisksInsufficientDetail,
                {'p0': detail},
              )
            : const LocalizedMessage(
                DomainModelL10nKey.valErrPoolDisksInsufficient,
              ),
      ValidationFailureCode.spaceNameEmpty =>
        const LocalizedMessage(DomainModelL10nKey.valErrSpaceNameEmpty),
      ValidationFailureCode.spaceNameInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrSpaceNameInvalid),
      ValidationFailureCode.spaceNameDuplicate => LocalizedMessage(
          DomainModelL10nKey.valErrSpaceNameDuplicate,
          {'p0': detail ?? ''},
        ),
      ValidationFailureCode.appNameEmpty =>
        const LocalizedMessage(DomainModelL10nKey.valErrAppNameEmpty),
      ValidationFailureCode.appNameInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrAppNameInvalid),
      ValidationFailureCode.hostPortInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrHostPortInvalid),
      ValidationFailureCode.hostPortInUse => LocalizedMessage(
          DomainModelL10nKey.valErrHostPortInUse,
          {'p0': detail ?? ''},
        ),
      ValidationFailureCode.mountPathInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrMountPathInvalid),
      ValidationFailureCode.tailscaleKeyInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrTailscaleKeyInvalid),
      ValidationFailureCode.zerotierIdInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrZerotierIdInvalid),
      ValidationFailureCode.usernameInvalid =>
        const LocalizedMessage(DomainModelL10nKey.valErrUsernameInvalid),
      ValidationFailureCode.passwordTooShort =>
        const LocalizedMessage(DomainModelL10nKey.valErrPasswordTooShort),
      ValidationFailureCode.passwordMismatch =>
        const LocalizedMessage(DomainModelL10nKey.valErrPasswordMismatch),
      ValidationFailureCode.invalidUrl =>
        const LocalizedMessage(DomainModelL10nKey.valErrInvalidUrl),
    };
  }

  /// Classifies raw connection/auth error strings into a typed [AuthFailureCode].
  static ({AuthFailureCode code, String? detectedVersion}) classifyErrorString(
    String raw,
  ) {
    final lower = raw.toLowerCase();
    final verMatch = RegExp(
      r'truenas version\s+([^\s]+)\s+(?:is older than|does not expose)',
      caseSensitive: false,
    ).firstMatch(raw);
    if (verMatch != null ||
        lower.contains('older than minimum supported') ||
        lower.contains('does not expose a compatible 25.10+') ||
        (lower.contains('/api/current') &&
            (lower.contains('404') || lower.contains('not upgraded')))) {
      return (
        code: AuthFailureCode.unsupportedTrueNasVersion,
        detectedVersion: verMatch?.group(1),
      );
    }
    if (lower.contains('api key authentication rejected')) {
      return (code: AuthFailureCode.apiKeyRejected, detectedVersion: null);
    }
    if (lower.contains('invalid administrator credentials') ||
        lower.contains('invalid username or password') ||
        lower.contains('authentication failed') ||
        lower.contains('invalid_credentials') ||
        lower.contains('enotauthenticated') ||
        lower.contains('login failed')) {
      return (code: AuthFailureCode.invalidCredentials, detectedVersion: null);
    }
    if (lower.contains('connection refused')) {
      return (code: AuthFailureCode.connectionRefused, detectedVersion: null);
    }
    if (lower.contains('timed out') || lower.contains('timeoutexception')) {
      return (code: AuthFailureCode.networkTimeout, detectedVersion: null);
    }
    if (lower.contains('failed host lookup') || lower.contains('nodename')) {
      return (code: AuthFailureCode.hostLookupFailed, detectedVersion: null);
    }
    if (lower.contains('no saved api key')) {
      return (code: AuthFailureCode.noSavedApiKey, detectedVersion: null);
    }
    if (lower.contains('wrong version number') ||
        lower.contains('handshakeexception')) {
      return (code: AuthFailureCode.tlsHandshakeFailed, detectedVersion: null);
    }
    return (code: AuthFailureCode.unknown, detectedVersion: null);
  }
}

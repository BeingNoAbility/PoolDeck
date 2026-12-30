import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';

class YamlBudgetExceededException implements Exception {
  const YamlBudgetExceededException(this.message);
  final String message;

  @override
  String toString() => message;
}

class YamlBudget {
  int _nodes = 0;

  void consume(int depth) {
    if (depth > ComposeAdapterAndLinter.maxYamlDepth) {
      throw YamlBudgetExceededException(
        'Compose YAML exceeded maximum safe nesting depth (${ComposeAdapterAndLinter.maxYamlDepth}).',
      );
    }
    _nodes++;
    if (_nodes > ComposeAdapterAndLinter.maxYamlNodes) {
      throw YamlBudgetExceededException(
        'Compose YAML exceeded maximum safe node expansion budget (${ComposeAdapterAndLinter.maxYamlNodes}); possible YAML alias bomb.',
      );
    }
  }
}

List<String> splitComposeColonOutsideBraces(String input) {
  final parts = <String>[];
  final buf = StringBuffer();
  var braceDepth = 0;
  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (ch == r'$' && i + 1 < input.length && input[i + 1] == '{') {
      braceDepth++;
      buf.write(r'${');
      i++;
      continue;
    }
    if (ch == '}' && braceDepth > 0) {
      braceDepth--;
      buf.write(ch);
      continue;
    }
    if (ch == ':' && braceDepth == 0) {
      parts.add(buf.toString());
      buf.clear();
      continue;
    }
    buf.write(ch);
  }
  parts.add(buf.toString());
  return parts;
}

String expandComposeVarDefaultsForAudit(String input, RegExp varRegex) {
  var current = input;
  for (var pass = 0; pass < 4 && current.contains(r'$'); pass++) {
    final next = current.replaceAllMapped(varRegex, (m) {
      final full = m.group(0)!;
      if (full == r'$$') return r'$';
      final op = m.group(2);
      final fallback = m.group(3);
      if ((op == ':-' || op == '-') && fallback != null) {
        return fallback;
      }
      return full;
    });
    if (next == current) break;
    current = next;
  }
  return current;
}

bool containsNonBuiltinComposeVarHelper(
  String input,
  RegExp varRegex,
  Set<String> builtins,
) {
  if (!input.contains(r'$')) return false;
  for (final m in varRegex.allMatches(input)) {
    if (m.group(0) == r'$$') continue;
    final name = m.group(1) ?? m.group(4);
    if (name != null && !builtins.contains(name)) {
      return true;
    }
  }
  return false;
}

/// Severity tier for Docker Compose security inspection findings.
enum ComposeRiskSeverity {
  /// High-risk privilege/host-escape setting — requires explicit checkbox
  /// acknowledgement in Dry-Run Preview before deployment.
  high,

  /// Moderate-risk best-practice advisory — shown clearly without blocking.
  medium,
}

/// Typed risk codes so EN/ZH UI copy is 100% structured and leak-tested.
enum ComposeRiskCode {
  privilegedContainer,
  dangerousCapabilities,
  hostNamespaceSharing,
  unconfinedSecurityOpt,
  rawHostDevicePassthrough,
  dockerSocketMount,
  rootOrEtcHostMount,
  writableVarLogMount,
  buildDirective,
  extendsDirective,
  hostNetworkMode,
  floatingLatestTag,
  explicitRootUser,
  weakDefaultPassword,
  reservedTrueNasPort,
}

/// Strategy for adapting a non-`/mnt/` host bind mount onto TrueNAS.
enum ComposeVolumeStrategy {
  /// Convert host path (e.g. `/DATA/AppData/$AppID/config`) into a managed
  /// Docker named volume under TrueNAS's `ix-apps` pool.
  namedVolume,

  /// Bind directly to a PoolDeck-managed ZFS Shared Space (`/mnt/<pool>/<ds>`).
  managedSpace,

  /// Keep the original host path unchanged (power-user override; must start with `/mnt/`).
  keepOriginal,
}

/// A single finding emitted by the Compose Security Linter (Rule 4).
class ComposeRiskFinding {
  const ComposeRiskFinding({
    required this.code,
    required this.severity,
    required this.serviceName,
    this.detail = '',
  });

  final ComposeRiskCode code;
  final ComposeRiskSeverity severity;
  final String serviceName;
  final String detail;

  bool get isHigh => severity == ComposeRiskSeverity.high;

  LocalizedMessage get titleMessage {
    return switch (code) {
      ComposeRiskCode.privilegedContainer =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskPrivilegedTitle),
      ComposeRiskCode.dangerousCapabilities =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskCapsTitle),
      ComposeRiskCode.hostNamespaceSharing =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskHostNsTitle),
      ComposeRiskCode.unconfinedSecurityOpt =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskSecOptTitle),
      ComposeRiskCode.rawHostDevicePassthrough =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskDevicesTitle),
      ComposeRiskCode.dockerSocketMount =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskDockerSockTitle),
      ComposeRiskCode.rootOrEtcHostMount =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskHostMountTitle),
      ComposeRiskCode.writableVarLogMount =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskWritableVarLogTitle),
      ComposeRiskCode.buildDirective =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskBuildDirectiveTitle),
      ComposeRiskCode.extendsDirective => const LocalizedMessage(
          DomainModelL10nKey.composeRiskExtendsDirectiveTitle,
        ),
      ComposeRiskCode.hostNetworkMode =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskHostNetTitle),
      ComposeRiskCode.floatingLatestTag =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskLatestTagTitle),
      ComposeRiskCode.explicitRootUser =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskRootUserTitle),
      ComposeRiskCode.weakDefaultPassword =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskWeakPwdTitle),
      ComposeRiskCode.reservedTrueNasPort =>
        const LocalizedMessage(DomainModelL10nKey.composeRiskReservedPortTitle),
    };
  }

  LocalizedMessage get descriptionMessage {
    final target = detail.isNotEmpty ? ' ($detail)' : '';
    return switch (code) {
      ComposeRiskCode.privilegedContainer => LocalizedMessage(
          DomainModelL10nKey.composeRiskPrivilegedDesc,
          {'p0': serviceName},
        ),
      ComposeRiskCode.dangerousCapabilities => LocalizedMessage(
          DomainModelL10nKey.composeRiskCapsDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.hostNamespaceSharing => LocalizedMessage(
          DomainModelL10nKey.composeRiskHostNsDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.unconfinedSecurityOpt => LocalizedMessage(
          DomainModelL10nKey.composeRiskSecOptDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.rawHostDevicePassthrough => LocalizedMessage(
          DomainModelL10nKey.composeRiskDevicesDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.dockerSocketMount => LocalizedMessage(
          DomainModelL10nKey.composeRiskDockerSockDesc,
          {'p0': serviceName},
        ),
      ComposeRiskCode.rootOrEtcHostMount => LocalizedMessage(
          DomainModelL10nKey.composeRiskHostMountDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.writableVarLogMount => LocalizedMessage(
          DomainModelL10nKey.composeRiskWritableVarLogDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.buildDirective => LocalizedMessage(
          DomainModelL10nKey.composeRiskBuildDirectiveDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.extendsDirective => LocalizedMessage(
          DomainModelL10nKey.composeRiskExtendsDirectiveDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.hostNetworkMode => LocalizedMessage(
          DomainModelL10nKey.composeRiskHostNetDesc,
          {'p0': serviceName},
        ),
      ComposeRiskCode.floatingLatestTag => LocalizedMessage(
          DomainModelL10nKey.composeRiskLatestTagDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.explicitRootUser => LocalizedMessage(
          DomainModelL10nKey.composeRiskRootUserDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.weakDefaultPassword => LocalizedMessage(
          DomainModelL10nKey.composeRiskWeakPwdDesc,
          {'p0': serviceName, 'p1': target},
        ),
      ComposeRiskCode.reservedTrueNasPort => LocalizedMessage(
          DomainModelL10nKey.composeRiskReservedPortDesc,
          {'p0': serviceName, 'p1': target},
        ),
    };
  }
}

/// Detected non-`/mnt/` volume binding candidate (Rule 1).
class ComposeVolumeCandidate {
  const ComposeVolumeCandidate({
    required this.id,
    required this.serviceName,
    required this.volumeIndex,
    required this.originalSource,
    required this.resolvedSource,
    required this.containerTarget,
    required this.readOnly,
    required this.suggestedNamedVolume,
    required this.recommendedStrategy,
    required this.isAlreadyMntPath,
  });

  final String id;
  final String serviceName;
  final int volumeIndex;
  final String originalSource;
  final String resolvedSource;
  final String containerTarget;
  final bool readOnly;
  final String suggestedNamedVolume;
  final ComposeVolumeStrategy recommendedStrategy;
  final bool isAlreadyMntPath;
}

/// User decision for a single volume candidate.
class ComposeVolumeChoice {
  const ComposeVolumeChoice({
    required this.strategy,
    this.managedSpacePath,
  });

  final ComposeVolumeStrategy strategy;
  final String? managedSpacePath;
}

/// Detected published host port entry (Rule 2).
class ComposePortCandidate {
  const ComposePortCandidate({
    required this.id,
    required this.serviceName,
    required this.portIndex,
    required this.hostPort,
    required this.containerPort,
    this.protocol,
    required this.hasConflict,
    required this.suggestedPort,
  });

  final String id;
  final String serviceName;
  final int portIndex;
  final int hostPort;
  final String containerPort;
  final String? protocol;
  final bool hasConflict;
  final int suggestedPort;
}

/// Optional `x-casaos` application metadata extracted from a Compose file.
class CasaOsAppMetadata {
  const CasaOsAppMetadata({
    this.titleEn = '',
    this.titleZh = '',
    this.taglineEn = '',
    this.taglineZh = '',
    this.descriptionEn = '',
    this.descriptionZh = '',
    this.category = '',
    this.iconUrl = '',
    this.author = '',
    this.portMap = '',
    this.mainService = '',
  });

  final String titleEn;
  final String titleZh;
  final String taglineEn;
  final String taglineZh;
  final String descriptionEn;
  final String descriptionZh;
  final String category;
  final String iconUrl;
  final String author;
  final String portMap;
  final String mainService;

  String displayTitle({
    required bool preferChineseMetadata,
    String fallback = '',
  }) {
    if (preferChineseMetadata && titleZh.isNotEmpty) return titleZh;
    if (titleEn.isNotEmpty) return titleEn;
    if (titleZh.isNotEmpty) return titleZh;
    return fallback;
  }

  String displayTagline({required bool preferChineseMetadata}) {
    if (preferChineseMetadata && taglineZh.isNotEmpty) return taglineZh;
    if (taglineEn.isNotEmpty) return taglineEn;
    if (taglineZh.isNotEmpty) return taglineZh;
    if (preferChineseMetadata && descriptionZh.isNotEmpty) return descriptionZh;
    return descriptionEn;
  }
}

/// Full analysis result from running the 4-rule TrueNAS Compose Adapter + Linter.
class ComposeAnalysisResult {
  const ComposeAnalysisResult({
    required this.isValidYaml,
    this.parseError,
    this.suggestedAppName = '',
    this.serviceNames = const [],
    this.includedPaths = const [],
    this.volumeCandidates = const [],
    this.portCandidates = const [],
    this.hasNon568PermissionHint = false,
    this.detectedNon568Details = const [],
    this.unresolvedEnvPlaceholders = const [],
    this.risks = const [],
    this.casaOsMeta,
  });

  final bool isValidYaml;
  final String? parseError;
  final String suggestedAppName;
  final List<String> serviceNames;
  final List<String> includedPaths;
  final List<ComposeVolumeCandidate> volumeCandidates;
  final List<ComposePortCandidate> portCandidates;
  final bool hasNon568PermissionHint;
  final List<String> detectedNon568Details;
  final List<String> unresolvedEnvPlaceholders;
  final List<ComposeRiskFinding> risks;
  final CasaOsAppMetadata? casaOsMeta;

  bool get usesInclude => includedPaths.isNotEmpty;
  bool get hasHighRisk => risks.any((r) => r.isHigh);
  bool get hasMediumRisk =>
      risks.any((r) => r.severity == ComposeRiskSeverity.medium);
  bool get hasPortConflicts => portCandidates.any((p) => p.hasConflict);
  bool get hasNonMntVolumes =>
      volumeCandidates.any((v) => !v.isAlreadyMntPath);
}

/// Adapted TrueNAS-ready Docker Compose output + ACL mount list + Dry-Run plan.
class AdaptedComposeResult {
  const AdaptedComposeResult({
    required this.isValid,
    this.errorReason,
    this.sanitizedAppName = '',
    this.adaptedYaml = '',
    this.grantAclMountPaths = const [],
    this.unresolvedEnvPlaceholders = const [],
    this.risks = const [],
    this.primaryWebPort,
  });

  final bool isValid;
  final String? errorReason;
  final String sanitizedAppName;
  final String adaptedYaml;
  final List<String> grantAclMountPaths;
  final List<String> unresolvedEnvPlaceholders;
  final List<ComposeRiskFinding> risks;
  final int? primaryWebPort;

  bool get hasHighRisk => risks.any((r) => r.isHigh);
}

